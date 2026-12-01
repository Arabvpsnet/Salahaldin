import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:salatime/helper/audio_handler.dart';

class _Player implements AudioPlayer {
  final indices = StreamController<int?>.broadcast();
  final events = StreamController<PlaybackEvent>.broadcast();
  int stops = 0;
  int disposals = 0;
  int loads = 0;
  int plays = 0;
  int? selectedIndex;
  Duration selectedPosition = Duration.zero;
  Duration playerPosition = Duration.zero;
  bool playerPlaying = false;
  @override
  Duration get position => playerPosition;
  @override
  bool get playing => playerPlaying;
  @override
  Future<void> play() async { plays++; playerPlaying = true; }
  @override
  Future<void> pause() async { playerPlaying = false; }
  @override
  Stream<PlaybackEvent> get playbackEventStream => events.stream;
  @override
  Stream<int?> get currentIndexStream => indices.stream;
  @override
  Future<Duration?> setAudioSource(
    AudioSource source, {
    bool preload = true,
    int? initialIndex,
    Duration? initialPosition,
  }) async {
    loads++;
    selectedIndex = initialIndex;
    selectedPosition = initialPosition ?? Duration.zero;
    playerPlaying = false;
    return Duration.zero;
  }

  @override
  Future<void> stop() async {
    stops++;
  }

  @override
  Future<void> dispose() async {
    disposals++;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'reloading playlists keeps one index listener and stop remains reusable',
    () async {
      final player = _Player();
      final handler = AudioPlayerHandler(player: player);
      final items = [
        {'path': 'https://example.com/1.mp3', 'sura_name': 'First'},
        {'path': 'https://example.com/2.mp3', 'sura_name': 'Second'},
      ];
      await handler.loadAudioFromApi(items);
      await handler.loadAudioFromApi(items);
      int events = 0;
      final subscription = handler.mediaItem.listen((_) => events++);
      await Future<void>.delayed(Duration.zero);
      final previous = events;
      player.indices.add(1);
      await Future<void>.delayed(Duration.zero);
      expect(handler.mediaItem.value?.title, 'Second');
      expect(events, previous + 1);
      await handler.stop();
      expect(player.stops, 1);
      expect(player.disposals, 0);
      await handler.loadAudioFromApi(items);
      expect(player.loads, 3);
      await subscription.cancel();
      await player.indices.close();
      await player.events.close();
    },
  );
  for (final wasPlaying in [false, true]) {
    test('download queue refresh preserves selected chapter, position and playing=$wasPlaying', () async {
      final player = _Player();
      final handler = AudioPlayerHandler(player: player);
      final items = [
        {'path': 'https://example.com/1.mp3', 'source_url': 'https://example.com/1.mp3', 'chapter_id': 1, 'sura_name': 'First'},
        {'path': 'file:///saved/2.mp3', 'source_url': 'https://example.com/2.mp3', 'chapter_id': 2, 'sura_name': 'Second'},
        {'path': 'file:///saved/3.mp3', 'source_url': 'https://example.com/3.mp3', 'chapter_id': 3, 'sura_name': 'Third'},
      ];
      await handler.loadAudioFromApi(items);
      player.indices.add(1);
      await Future<void>.delayed(Duration.zero);
      player.playerPosition = const Duration(seconds: 42);
      player.playerPlaying = wasPlaying;
      // Removing an unrelated download must not jump to the first recording.
      final refreshed = items.map((row) => Map<String, dynamic>.from(row)).toList();
      refreshed[2]['path'] = 'https://example.com/3.mp3';
      await handler.loadAudioFromApi(refreshed, preservePlayback: true);
      expect(player.selectedIndex, 1);
      expect(player.selectedPosition, const Duration(seconds: 42));
      expect(player.playerPlaying, wasPlaying);
      expect(handler.mediaItem.value?.title, 'Second');
      // The active recording can switch between local and remote paths without losing identity.
      refreshed[1]['path'] = 'https://example.com/2.mp3';
      player.playerPosition = const Duration(seconds: 51);
      player.playerPlaying = wasPlaying;
      await handler.loadAudioFromApi(refreshed, preservePlayback: true);
      expect(player.selectedIndex, 1);
      expect(player.selectedPosition, const Duration(seconds: 51));
      expect(player.playerPlaying, wasPlaying);
      expect(handler.mediaItem.value?.id, 'https://example.com/2.mp3');
      await player.indices.close();
      await player.events.close();
    });
  }

}
