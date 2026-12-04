import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salatime/service/quran/quran_recitation_cache.dart';

void main() {
  test('concurrent downloads respect the total cap and deletion frees space', () async {
    final root = await Directory.systemTemp.createTemp('quran-cache-test');
    addTearDown(() => root.delete(recursive: true));
    final bytes = <int>[0x49, 0x44, 0x33, ...List.filled(1021, 0)];
    final client = MockClient((_) async => http.Response.bytes(bytes, 200));
    final cache = QuranRecitationCache(client: client, storageRoot: root, capacityBytes: 1500);
    const first = 'https://server7.mp3quran.net/reciter/001.mp3';
    const second = 'https://server7.mp3quran.net/reciter/002.mp3';
    final installed = cache.download(first);
    final refused = expectLater(cache.download(second), throwsStateError);
    await installed;
    await refused;
    expect(await cache.cachedUrl(second), isNull);
    final reopened = QuranRecitationCache(client: client, storageRoot: root, capacityBytes: 1500);
    expect(await reopened.cachedUrl(first), isNotNull);
    await reopened.remove(first);
    expect(await reopened.cachedUrl(first), isNull);
    expect(await reopened.download(second), startsWith('file:'));
  });

  group('Quran recitation source validation', () {
    const source = 'https://server7.mp3quran.net/reciter/001.mp3';

    test('accepts official HTTPS audio and uses a deterministic cache key', () {
      expect(QuranRecitationCache.validateAudioSource(source).host,
          'server7.mp3quran.net');
      expect(QuranRecitationCache.audioFilename(source),
          QuranRecitationCache.audioFilename(source));
      expect(QuranRecitationCache.audioFilename(source), endsWith('.mp3'));
    });

    test('rejects untrusted or redirected endpoints', () {
      for (final url in [
        'http://server7.mp3quran.net/reciter/001.mp3',
        'https://mp3quran.net.evil.example/reciter/001.mp3',
        'https://server7.mp3quran.net/reciter/001.mp3?token=x',
        'https://server7.mp3quran.net:8080/reciter/001.mp3',
        'https://server7.mp3quran.net/reciter/001.mp3#fragment',
        'https://user@server7.mp3quran.net/reciter/001.mp3',
        'https://server7.mp3quran.net/reciter/001.txt',
        'https://example.org/001.mp3',
      ]) {
        expect(() => QuranRecitationCache.validateAudioSource(url),
            throwsArgumentError, reason: url);
      }
    });
  });
}
