import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salatime/service/quran/licensed_quran_repository.dart';
import 'package:salatime/service/quran/quran_recitation_cache.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('bundled editions match the pinned upstream source bytes', () async {
    // bahaback-hub/quran-app at c2c235ea175e89e28297a4fe2936f333ff3c4758.
    const expected = {
      'tafsir/muyassar.json':
          '34acefa4cd07ede096ec74212590c1ae1eb6901fcaea185051e51e7833505efa',
      'translations/en.pickthall.json':
          'e731d9bce22575faba22b1f3de21c18b647711c33de074b89fe8d6f8384b01c5',
      'translations/en.sahih.json':
          '496ff9f8f5cafa6619c6605e0f3d7a30138cabad9a71976c3f8308c082a96454',
      'translations/en.yusufali.json':
          'f8d806eea650aa6c37bd6804e78eb36133d5e0e6c352115d0c605ed0dfade7fa',
      'translations/fr.hamidullah.json':
          'a4d6ee05b614c6dbd9175046d1becc97f0ebde746832833adbeee1feb1e5ff98',
      'translations/ur.jalandhry.json':
          '0fb319f2f22931b9aa773221710d0c6e03ca078b24e6822591987a33147a67f7',
    };
    for (final entry in expected.entries) {
      final data = await File('assets/quran/licensed/${entry.key}').readAsBytes();
      expect(sha256.convert(data).toString(), entry.value, reason: entry.key);
    }
  });

  test('all six transferred Quran editions are complete and readable offline',
      () async {
    final repository = LicensedQuranRepository();
    expect(LicensedQuranRepository.editions.length, 6);
    for (final edition in LicensedQuranRepository.editions) {
      final first = await repository.read(1, edition.id);
      final finalSurah = await repository.read(114, edition.id);
      expect(first, hasLength(7), reason: edition.id);
      expect(finalSurah, hasLength(6), reason: edition.id);
      if (edition.isTafsir) {
        // Upstream stores chapter-2 keys in lexical order (1,10,100...).
        // Read by canonical ayah identity without changing the source.
        expect(await repository.read(2, edition.id), hasLength(286));
      }
      expect(first.every((text) => text.trim().isNotEmpty), isTrue);
      expect(finalSurah.every((text) => text.trim().isNotEmpty), isTrue);
      expect(edition.credit, isNotEmpty);
      expect(edition.title, isNotEmpty);
    }
  });

  test('refuses invalid Quran identities instead of substituting other editions',
      () async {
    final repository = LicensedQuranRepository();
    expect(
      () => repository.read(115, 'en.sahih'),
      throwsRangeError,
    );
    expect(
      () => repository.read(1, 'unknown'),
      throwsArgumentError,
    );
    expect(
      () => parseLicensedQuranAsset({
        'id': 'en.sahih',
        'kind': 'translation',
        'raw': '{}',
      }),
      throwsFormatException,
    );
    expect(
      () => parseLicensedQuranAsset({
        'id': 'ar.muyassar',
        'kind': 'tafsir',
        'raw': '{"1": []}',
      }),
      throwsFormatException,
    );
  });

  test('offline MP3 source only accepts trusted HTTPS MP3Quran hosts', () {
    final accepted = QuranRecitationCache.validateAudioSource(
      'https://server7.mp3quran.net/s_gmd/001.mp3',
    );
    expect(accepted.host, 'server7.mp3quran.net');
    expect(
      QuranRecitationCache.audioFilename(accepted.toString()),
      matches(RegExp(r'^[0-9a-f]{64}\.mp3$')),
    );
    for (final uri in [
      'http://server7.mp3quran.net/s_gmd/001.mp3',
      'https://mp3quran.net.evil.example/s_gmd/001.mp3',
      'https://server7.mp3quran.net/s_gmd/001.mp3?token=abc',
      'https://user:pass@server7.mp3quran.net/s_gmd/001.mp3',
      'https://server7.mp3quran.net/s_gmd/../../etc/passwd',
      'https://example.com/001.mp3',
    ]) {
      expect(
        () => QuranRecitationCache.validateAudioSource(uri),
        throwsArgumentError,
        reason: uri,
      );
    }
  });
}
