import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:salatime/service/analytics/app_analytics_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SharedPreferences prefs;
  late _FakeSink sink;

  AppAnalyticsService create({
    AppAnalyticsSink? overrideSink,
    AnalyticsSinkFactory? factory,
    bool enabledInBuild = true,
    Duration timeout = const Duration(milliseconds: 30),
  }) => AppAnalyticsService(
    preferences: prefs,
    sink: factory == null ? (overrideSink ?? sink) : null,
    sinkFactory: factory,
    enabledInBuild: enabledInBuild,
    sdkTimeout: timeout,
  );

  Future<void> settle() async {
    for (var i = 0; i < 12; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    sink = _FakeSink();
  });

  test(
    'first screens queue without waiting for Firebase and preserve order',
    () async {
      final configured = Completer<AppAnalyticsSink?>();
      final service = create(factory: () => configured.future);
      final initialization = service.initialize();

      await service.screenViewed('home');
      await service.screenViewed('settings');
      await service.appAction(AppAnalyticsAction.accountSignIn);
      expect(sink.events, isEmpty);

      configured.complete(sink);
      await initialization;
      await settle();
      expect(sink.events, [
        'screen:home',
        'screen:settings',
        'account_sign_in',
      ]);
      expect(sink.collectionChanges, [true]);
      expect(service.available, true);
    },
  );

  test('initialize only calls its factory once', () async {
    var calls = 0;
    final service = create(
      factory: () async {
        calls++;
        return sink;
      },
    );
    await Future.wait([service.initialize(), service.initialize()]);
    expect(calls, 1);
    expect(sink.collectionChanges, [true]);
  });

  test(
    'only known screens are accepted and no arbitrary event parameters exist',
    () async {
      final service = create();
      await service.initialize();
      for (final invalid in [
        'home?email=person@example.net',
        '/quran/2/255',
        'Surah Al-Baqarah',
        'audio_person_name',
        'HOME',
        '',
      ]) {
        await service.screenViewed(invalid);
      }
      await service.screenViewed('quran_reader');
      await settle();
      expect(sink.events, ['screen:quran_reader']);
    },
  );

  test(
    'duplicate rebuilds collapse but returning to a screen is recorded',
    () async {
      final service = create();
      await service.initialize();
      await service.screenViewed('home');
      await service.screenViewed('home');
      await service.screenViewed('settings');
      await service.screenViewed('settings');
      await service.screenViewed('home');
      await settle();
      expect(sink.events, ['screen:home', 'screen:settings', 'screen:home']);
    },
  );

  test('early memory queue stays bounded', () async {
    final configured = Completer<AppAnalyticsSink?>();
    final service = create(factory: () => configured.future);
    final initialization = service.initialize();
    await service.screenViewed('home');
    for (var i = 0; i < AppAnalyticsService.maxPendingEvents + 10; i++) {
      await service.appAction(AppAnalyticsAction.cloudSync);
    }
    configured.complete(sink);
    await initialization;
    await settle();
    expect(sink.events.length, AppAnalyticsService.maxPendingEvents);
    expect(sink.events.every((event) => event == 'cloud_sync'), true);
  });

  test(
    'saved opt-out persists across service restart and native consent is off',
    () async {
      final service = create();
      await service.initialize();
      await service.setCollectionEnabled(false);
      await service.screenViewed('home');
      await service.appAction(AppAnalyticsAction.accountSignUp);
      final restarted = create();
      await restarted.initialize();
      await restarted.screenViewed('home');
      await settle();
      expect(restarted.collectionPreference.value, false);
      expect(restarted.collectionEnabled, false);
      expect(prefs.getBool(AppAnalyticsService.preferenceKey), false);
      expect(sink.events, isEmpty);
      expect(sink.collectionChanges, [true, false, false]);
      expect(sink.resets, 1);
    },
  );

  test(
    'debug/profile suppression does not rewrite the user preference',
    () async {
      await prefs.setBool(AppAnalyticsService.preferenceKey, true);
      final service = create(enabledInBuild: false);
      await service.initialize();
      await service.screenViewed('home');
      await service.appAction(AppAnalyticsAction.accountSignIn);
      await settle();
      expect(service.collectionPreference.value, true);
      expect(service.collectionEnabled, false);
      expect(prefs.getBool(AppAnalyticsService.preferenceKey), true);
      expect(sink.collectionChanges, [false]);
      expect(sink.events, isEmpty);
    },
  );

  test(
    'opt-out during initialization drops queued screens and actions',
    () async {
      final configured = Completer<AppAnalyticsSink?>();
      final service = create(factory: () => configured.future);
      final initialization = service.initialize();
      await service.screenViewed('home');
      await service.appAction(AppAnalyticsAction.cloudSync);
      await service.setCollectionEnabled(false);
      configured.complete(sink);
      await initialization;
      await settle();
      expect(sink.collectionChanges, [false]);
      expect(sink.events, isEmpty);
    },
  );

  test('opting back in does not replay old queued events', () async {
    sink.blockFirstEvent = Completer<void>();
    final service = create();
    await service.initialize();
    await service.screenViewed('home');
    await service.screenViewed('settings');
    await service.appAction(AppAnalyticsAction.accountSignIn);
    await service.setCollectionEnabled(false);
    await service.setCollectionEnabled(true);
    await service.screenViewed('settings');
    sink.blockFirstEvent!.complete();
    await settle();
    expect(sink.events, ['screen:home', 'screen:settings']);
    expect(sink.resets, 1);
  });

  test(
    'missing Firebase configuration never prevents app navigation',
    () async {
      final service = create(factory: () async => null);
      await service.screenViewed('home');
      await service.initialize();
      await service.screenViewed('settings');
      await service.setCollectionEnabled(false);
      await settle();
      expect(service.available, false);
      expect(sink.events, isEmpty);
    },
  );

  test('factory and SDK initialization errors are swallowed', () async {
    final factoryFailure = create(
      factory: () async => throw StateError('missing config'),
    );
    await factoryFailure.screenViewed('home');
    await expectLater(factoryFailure.initialize(), completes);
    expect(factoryFailure.available, false);

    sink.failConfiguration = true;
    final sdkFailure = create();
    await sdkFailure.screenViewed('home');
    await expectLater(sdkFailure.initialize(), completes);
    expect(sdkFailure.available, false);
    expect(sink.events, isEmpty);
  });

  test('an SDK event failure does not prevent subsequent statistics', () async {
    final service = create();
    await service.initialize();
    sink.failNextEvent = true;
    await service.screenViewed('home');
    await service.screenViewed('settings');
    await settle();
    expect(sink.events, ['screen:settings']);
    expect(service.available, true);
  });

  test(
    'a stalled factory times out without retaining the memory queue',
    () async {
      final configured = Completer<AppAnalyticsSink?>();
      final service = create(factory: () => configured.future);
      await service.screenViewed('home');
      await expectLater(service.initialize(), completes);
      configured.complete(sink);
      await service.screenViewed('settings');
      await settle();
      expect(service.available, false);
      expect(sink.events, isEmpty);
      expect(sink.collectionChanges, isEmpty);
    },
  );

  test(
    'a stalled event times out and does not block the following screen',
    () async {
      sink.blockFirstEvent = Completer<void>();
      final service = create();
      await service.initialize();
      await service.screenViewed('home');
      await service.screenViewed('settings');
      await Future<void>.delayed(const Duration(milliseconds: 45));
      await settle();
      expect(sink.events, ['screen:home', 'screen:settings']);
      sink.blockFirstEvent!.complete();
    },
  );

  test('SDK failure when disabling still preserves user opt-out', () async {
    final service = create();
    await service.initialize();
    sink.failConfiguration = true;
    await expectLater(service.setCollectionEnabled(false), completes);
    await service.screenViewed('home');
    await settle();
    expect(service.collectionPreference.value, false);
    expect(service.collectionEnabled, false);
    expect(prefs.getBool(AppAnalyticsService.preferenceKey), false);
    expect(sink.events, isEmpty);
  });
}

class _FakeSink implements AppAnalyticsSink {
  final List<String> events = [];
  final List<bool> collectionChanges = [];
  int resets = 0;
  bool failConfiguration = false;
  bool failNextEvent = false;
  Completer<void>? blockFirstEvent;
  bool _didBlock = false;

  @override
  Future<void> setCollectionEnabled(bool enabled) async {
    collectionChanges.add(enabled);
    if (failConfiguration) throw StateError('SDK configuration failed');
  }

  @override
  Future<void> screenViewed(String screenName) => _record('screen:$screenName');

  @override
  Future<void> appAction(String eventName) => _record(eventName);

  Future<void> _record(String event) async {
    if (failNextEvent) {
      failNextEvent = false;
      throw StateError('SDK event failed');
    }
    events.add(event);
    if (!_didBlock && blockFirstEvent != null) {
      _didBlock = true;
      await blockFirstEvent!.future;
    }
  }

  @override
  Future<void> resetData() async => resets++;
}
