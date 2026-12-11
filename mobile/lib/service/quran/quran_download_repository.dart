import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as hashes;
import 'package:cryptography/cryptography.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:salatime/data/model/response/quran_translation_source.dart';
import 'package:salatime/service/quran/quran_translation_repository.dart'
    show QuranTranslationVerse;
import 'package:salatime/service/reading/reading_progress_models.dart';

const _maxCatalog = 512 * 1024;
const _maxPack = 24 * 1024 * 1024;
const _maxStored = 34 * 1024 * 1024;
final _editionId = RegExp(r'^[a-z0-9_]{2,100}$');
final _digest = RegExp(r'^[a-f0-9]{64}$');
final _language = RegExp(r'^[a-z]{2,3}(-[A-Za-z0-9]{2,8}){0,3}$');
final _version = RegExp(r'^[0-9]{1,6}(\.[0-9]{1,6}){1,5}$');

Map<String, dynamic> _object(Object? value) {
  if (value is! Map<String, dynamic>) {
    throw const FormatException('Expected Quran library object');
  }
  return value;
}

int compareQuranVersions(String a, String b) {
  if (!_version.hasMatch(a) || !_version.hasMatch(b)) {
    throw const FormatException('Invalid publisher version');
  }
  final first = a.split('.').map(int.parse).toList();
  final second = b.split('.').map(int.parse).toList();
  final length = first.length > second.length ? first.length : second.length;
  for (var i = 0; i < length; i++) {
    final x = i < first.length ? first[i] : 0;
    final y = i < second.length ? second[i] : 0;
    if (x != y) return x.compareTo(y);
  }
  return 0;
}

class QuranPackDescriptor {
  const QuranPackDescriptor._(this.source, this.sha256, this.bytes);

  final QuranTranslationSource source;
  final String sha256;
  final int bytes;
  String get id => source.editionKey;

  factory QuranPackDescriptor.fromJson(Map<String, dynamic> value) {
    final source = QuranTranslationSource.fromJson(_object(value['source']));
    final checksum = value['sha256'];
    final size = value['bytes'];
    if (!_editionId.hasMatch(source.editionKey) ||
        !_language.hasMatch(source.languageCode) ||
        !_version.hasMatch(source.version) ||
        source.title.length > 512 ||
        source.publisher.length > 512 ||
        source.sourceUrl !=
            'https://quranenc.com/en/browse/${source.editionKey}' ||
        checksum is! String ||
        !_digest.hasMatch(checksum) ||
        size is! int ||
        size < 1 ||
        size > _maxPack) {
      throw const FormatException('Invalid Quran package descriptor');
    }
    return QuranPackDescriptor._(source, checksum, size);
  }
}

class QuranSignedCatalog {
  const QuranSignedCatalog._(this.envelope, this.editions);

  final String envelope;
  final Map<String, QuranPackDescriptor> editions;

  static Future<QuranSignedCatalog> verify(
    String envelope,
    List<int> publicKey,
  ) async {
    if (utf8.encode(envelope).length > _maxCatalog || publicKey.length != 32) {
      throw const FormatException('Invalid Quran catalog size or key');
    }
    final wrapper = _object(jsonDecode(envelope));
    final payload = wrapper['payload'];
    final signature = wrapper['signature'];
    if (payload is! String || signature is! String) {
      throw const FormatException('Missing catalog signature');
    }
    final raw = base64Decode(payload);
    final sig = base64Decode(signature);
    if (sig.length != 64 || raw.length > _maxCatalog) {
      throw const FormatException('Invalid catalog signature');
    }
    final trusted = await Ed25519().verify(
      raw,
      signature: Signature(
        sig,
        publicKey: SimplePublicKey(publicKey, type: KeyPairType.ed25519),
      ),
    );
    if (!trusted) throw const FormatException('Untrusted Quran catalog');
    final decoded = _object(jsonDecode(utf8.decode(raw)));
    final rows = decoded['editions'];
    if (decoded['schemaVersion'] != 1 || rows is! List || rows.length > 400) {
      throw const FormatException('Unsupported Quran catalog');
    }
    final editions = <String, QuranPackDescriptor>{};
    for (final row in rows) {
      final item = QuranPackDescriptor.fromJson(_object(row));
      if (editions.containsKey(item.id)) {
        throw const FormatException('Duplicate Quran edition');
      }
      editions[item.id] = item;
    }
    return QuranSignedCatalog._(envelope, Map.unmodifiable(editions));
  }
}

class QuranDownloadedPack {
  const QuranDownloadedPack._(this.descriptor, this.chapters);

  final QuranPackDescriptor descriptor;
  final Map<int, List<QuranTranslationVerse>> chapters;

  static QuranDownloadedPack parse(
    QuranPackDescriptor descriptor,
    List<int> bytes,
  ) {
    if (bytes.length != descriptor.bytes ||
        hashes.sha256.convert(bytes).toString() != descriptor.sha256) {
      throw const FormatException('Quran package checksum mismatch');
    }
    final document = _object(jsonDecode(utf8.decode(bytes)));
    final source = _object(document['source']);
    final expected = descriptor.source.toJson();
    if (document['schemaVersion'] != 1 ||
        expected.entries.any((e) => source[e.key] != e.value)) {
      throw const FormatException('Quran package source mismatch');
    }
    final rows = _object(document['chapters']);
    if (rows.length != 114) {
      throw const FormatException('Incomplete Quran package');
    }
    final chapters = <int, List<QuranTranslationVerse>>{};
    for (var s = 1; s <= 114; s++) {
      final verses = _object(rows['$s']);
      final count = QuranReadingKeys.verseCounts[s - 1];
      if (verses.length != count) {
        throw const FormatException('Incomplete Quran chapter');
      }
      final chapter = <QuranTranslationVerse>[];
      for (var a = 1; a <= count; a++) {
        final row = _object(verses['$a']);
        final text = row['translation'];
        final notes = row['footnotes'];
        if (row.length != 2 ||
            text is! String ||
            text.trim().isEmpty ||
            notes is! String ||
            text.contains('\u0000') ||
            notes.contains('\u0000')) {
          throw const FormatException('Invalid Quran verse or notes');
        }
        chapter.add(QuranTranslationVerse(translation: text, footnotes: notes));
      }
      chapters[s] = List.unmodifiable(chapter);
    }
    return QuranDownloadedPack._(descriptor, Map.unmodifiable(chapters));
  }
}

/// Explicitly configured, first-party HTTPS origin and pinned Ed25519 public key.
/// Remote content is never executed, and the bundled Arabic text is untouched.
class QuranDownloadRepository {
  QuranDownloadRepository({
    required Uri base,
    required List<int> publicKey,
    Directory? directory,
    http.Client? client,
  }) : _base = _validateBase(base),
       _key = List.unmodifiable(publicKey),
       _directory = directory,
       _client = client {
    if (_key.length != 32) throw ArgumentError('Invalid Quran library key');
  }

  final Uri _base;
  final List<int> _key;
  final Directory? _directory;
  final http.Client? _client;

  static QuranDownloadRepository? configured() {
    const url = String.fromEnvironment('QURAN_LIBRARY_URL');
    const key = String.fromEnvironment('QURAN_LIBRARY_PUBLIC_KEY');
    if (url.isEmpty || key.isEmpty) return null;
    try {
      return QuranDownloadRepository(
        base: Uri.parse(url),
        publicKey: base64Decode(key),
      );
    } catch (_) {
      return null;
    }
  }

  static Uri _validateBase(Uri uri) {
    if (uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.port != 443 ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      throw ArgumentError('A dedicated HTTPS Quran library URL is required');
    }
    return uri.path.endsWith('/') ? uri : uri.replace(path: '${uri.path}/');
  }

  Future<Directory> _folder() async {
    final parent = _directory ?? await getApplicationSupportDirectory();
    final dir = Directory('${parent.path}/verified-quran-library-v1');
    return dir.create(recursive: true);
  }

  Future<Uint8List> _download(String path, int limit) async {
    final client = _client ?? http.Client();
    final request = http.Request('GET', _base.resolve(path))
      ..followRedirects = false;
    try {
      return await (() async {
        final response = await client.send(request);
        if (response.statusCode != 200 ||
            (response.contentLength ?? 0) > limit) {
          throw StateError('Quran library download refused');
        }
        final bytes = BytesBuilder(copy: false);
        await for (final chunk in response.stream) {
          if (chunk.length > limit - bytes.length) {
            throw const FormatException('Quran download exceeds limit');
          }
          bytes.add(chunk);
        }
        return bytes.takeBytes();
      })().timeout(const Duration(minutes: 2));
    } finally {
      if (_client == null) client.close();
    }
  }

  Future<QuranSignedCatalog> catalog() async => QuranSignedCatalog.verify(
    utf8.decode(await _download('catalog.json', _maxCatalog)),
    _key,
  );

  Future<File> _file(String id) async {
    if (!_editionId.hasMatch(id)) {
      throw ArgumentError('Invalid Quran edition identifier');
    }
    return File('${(await _folder()).path}/$id.json');
  }

  Future<QuranDownloadedPack> read(String id) async {
    final file = await _file(id);
    if (await file.length() > _maxStored) {
      throw const FormatException('Stored Quran edition exceeds limit');
    }
    final wrapper = _object(jsonDecode(await file.readAsString()));
    final envelope = wrapper['catalog'];
    final body = wrapper['pack'];
    if (envelope is! String || body is! String) {
      throw const FormatException('Invalid stored Quran package');
    }
    final catalog = await QuranSignedCatalog.verify(envelope, _key);
    final descriptor = catalog.editions[id];
    if (descriptor == null) {
      throw const FormatException('Stored edition not in signed catalog');
    }
    return QuranDownloadedPack.parse(descriptor, base64Decode(body));
  }

  Future<Map<String, QuranPackDescriptor>> installed() async {
    final result = <String, QuranPackDescriptor>{};
    await for (final entry in (await _folder()).list(followLinks: false)) {
      if (entry is! File) continue;
      final name = entry.uri.pathSegments.last;
      if (!name.endsWith('.json')) continue;
      final id = name.substring(0, name.length - 5);
      if (!_editionId.hasMatch(id)) continue;
      try {
        result[id] = (await read(id)).descriptor;
      } catch (_) {
        // A corrupt pack is never displayed or substituted.
      }
    }
    return Map.unmodifiable(result);
  }

  Future<void> install(QuranSignedCatalog catalog, String id) async {
    // Reverify even a cached catalog under this repository's pinned key.
    final trusted = await QuranSignedCatalog.verify(catalog.envelope, _key);
    final next = trusted.editions[id];
    if (next == null) throw ArgumentError('Unknown Quran edition');
    final target = await _file(id);
    if (await target.exists()) {
      QuranPackDescriptor? previous;
      try {
        previous = (await read(id)).descriptor;
      } catch (_) {
        // A verified download can repair a corrupt local file.
      }
      if (previous != null) {
        final order = compareQuranVersions(
          next.source.version,
          previous.source.version,
        );
        if (order < 0 ||
            (order == 0 && next.sha256 != previous.sha256)) {
          throw const FormatException('Quran version rollback or mutation');
        }
        if (order == 0) return;
      }
    }
    final body = await _download(
      'packs/$id/${next.sha256}.json',
      next.bytes,
    );
    QuranDownloadedPack.parse(next, body);
    final folder = await _folder();
    final stage = await folder.createTemp('.download-');
    try {
      final file = File('${stage.path}/edition.json');
      await file.writeAsString(
        jsonEncode({'catalog': trusted.envelope, 'pack': base64Encode(body)}),
        flush: true,
      );
      // Same filesystem, atomic replacement; a failed validation leaves old data.
      await file.rename(target.path);
    } finally {
      await stage.delete(recursive: true);
    }
  }

  Future<void> remove(String id) async {
    final file = await _file(id);
    if (await file.exists()) await file.delete();
  }
}
