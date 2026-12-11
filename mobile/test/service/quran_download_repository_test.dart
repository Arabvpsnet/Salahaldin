import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' as hashes;
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:salatime/service/quran/quran_download_repository.dart';
import 'package:salatime/service/reading/reading_progress_models.dart';

Map<String, dynamic> source(String version) => {
  'languageCode': 'tr',
  'editionKey': 'turkish_mokhtasar',
  'title': 'Synthetic test edition',
  'publisher': 'Synthetic test publisher',
  'version': version,
  'sourceUrl': 'https://quranenc.com/en/browse/turkish_mokhtasar',
  'isTafsir': true,
};

List<int> pack(String version, {bool incomplete = false}) => utf8.encode(
  jsonEncode({
    'schemaVersion': 1,
    'source': source(version),
    'chapters': {
      for (var s = 1; s <= (incomplete ? 113 : 114); s++)
        '$s': {
          for (var a = 1; a <= QuranReadingKeys.verseCounts[s - 1]; a++)
            '$a': {'translation': 'Synthetic fixture $s:$a', 'footnotes': ''},
        },
    },
  }),
);

Future<String> signedCatalog(
  KeyPair key,
  String version,
  List<int> bytes,
) async {
  final raw = utf8.encode(jsonEncode({
    'schemaVersion': 1,
    'editions': [
      {
        'source': source(version),
        'bytes': bytes.length,
        'sha256': hashes.sha256.convert(bytes).toString(),
      },
    ],
  }));
  final signature = await Ed25519().sign(raw, keyPair: key);
  return jsonEncode({
    'payload': base64Encode(raw),
    'signature': base64Encode(signature.bytes),
  });
}

void main() {
  test('signed catalog rejects a changed payload and unknown signing key', () async {
    final key = await Ed25519().newKeyPair();
    final public = (await key.extractPublicKey()).bytes;
    final bytes = pack('1.0');
    final envelope = await signedCatalog(key, '1.0', bytes);
    final verified = await QuranSignedCatalog.verify(envelope, public);
    expect(verified.editions.keys, ['turkish_mokhtasar']);
    final changed = jsonDecode(envelope) as Map<String, dynamic>;
    changed['payload'] = base64Encode(utf8.encode('{}'));
    await expectLater(
      QuranSignedCatalog.verify(jsonEncode(changed), public),
      throwsFormatException,
    );
    final another = await Ed25519().newKeyPair();
    await expectLater(
      QuranSignedCatalog.verify(envelope, (await another.extractPublicKey()).bytes),
      throwsFormatException,
    );
  });

  test('signed but incomplete editions cannot be installed', () async {
    final key = await Ed25519().newKeyPair();
    final bytes = pack('1.0', incomplete: true);
    final catalog = await QuranSignedCatalog.verify(
      await signedCatalog(key, '1.0', bytes),
      (await key.extractPublicKey()).bytes,
    );
    expect(
      () => QuranDownloadedPack.parse(catalog.editions.values.single, bytes),
      throwsFormatException,
    );
  });

  test('atomic install, offline read, corruption rejection and rollback protection', () async {
    final dir = await Directory.systemTemp.createTemp('quran-download-test-');
    addTearDown(() => dir.delete(recursive: true));
    final key = await Ed25519().newKeyPair();
    final public = (await key.extractPublicKey()).bytes;
    var bytes = pack('1.0');
    var envelope = await signedCatalog(key, '1.0', bytes);
    final client = MockClient((request) async {
      expect(request.url.host, 'example.test');
      expect(request.followRedirects, isFalse);
      return request.url.path.endsWith('/catalog.json')
          ? http.Response(envelope, 200)
          : http.Response.bytes(bytes, 200);
    });
    final repo = QuranDownloadRepository(
      base: Uri.parse('https://example.test/library'),
      publicKey: public,
      directory: dir,
      client: client,
    );
    final initial = await repo.catalog();
    await repo.install(initial, 'turkish_mokhtasar');
    expect((await repo.read('turkish_mokhtasar')).chapters[1]!.length, 7);
    expect((await repo.installed()).length, 1);

    bytes = pack('1.1');
    envelope = await signedCatalog(key, '1.1', bytes);
    final update = await repo.catalog();
    bytes = List<int>.filled(bytes.length, 0);
    await expectLater(repo.install(update, 'turkish_mokhtasar'), throwsFormatException);
    expect((await repo.read('turkish_mokhtasar')).descriptor.source.version, '1.0');

    bytes = pack('1.1');
    await repo.install(update, 'turkish_mokhtasar');
    expect((await repo.read('turkish_mokhtasar')).descriptor.source.version, '1.1');
    await expectLater(repo.install(initial, 'turkish_mokhtasar'), throwsFormatException);

    await repo.remove('turkish_mokhtasar');
    expect(await repo.installed(), isEmpty);
  });

  test('publisher versions compare numerically', () {
    expect(compareQuranVersions('1.10', '1.9'), greaterThan(0));
    expect(compareQuranVersions('1.0', '1.0.0'), 0);
  });
}
