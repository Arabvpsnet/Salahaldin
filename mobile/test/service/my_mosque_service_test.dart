import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:salatime/services/my_mosque_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

String body({
  String id = 'fredericia',
  String timezone = 'Europe/Copenhagen',
  Object? timetable,
  Object? iqama,
}) =>
    jsonEncode({
      'schemaVersion': 1,
      'mosqueId': id,
      'city': 'Fredericia',
      'timezone': timezone,
      'timetable':
          timetable ??
          {
            '2027-03-28': [
              '04:51',
              '06:47',
              '13:21',
              '16:51',
              '19:52',
              '21:36',
            ],
          },
      'dailyIqama':
          iqama ??
          {
            '2027-03-28': {'fajr': '05:20', 'maghrib': '19:57'},
          },
    });

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('parses a published schedule and maps maghrib iqama', () {
    final day = MosqueSchedule.parse(body()).day(DateTime(2027, 3, 28))!;
    expect(day.map((r) => r.time), [
      '04:51',
      '06:47',
      '13:21',
      '16:51',
      '19:52',
      '21:36',
    ]);
    expect(day.first.iqama, '05:20');
    expect(day[4].prayer, 'magrib');
    expect(day[4].iqama, '19:57');
    expect(day[1].iqama, isNull);
    expect(MosqueSchedule.parse(body()).day(DateTime(2027, 3, 29)), isNull);
  });

  test('today is the mosque\'s civil date, not the phone\'s', () {
    final schedule = MosqueSchedule.parse(body());
    // 23:30 UTC on 27 March is already 28 March in Copenhagen (UTC+1).
    expect(
      schedule.mosqueToday(DateTime.utc(2027, 3, 27, 23, 30)),
      DateTime(2027, 3, 28),
    );
    expect(
      schedule.mosqueToday(DateTime.utc(2027, 3, 27, 22, 30)),
      DateTime(2027, 3, 27),
    );
  });

  test('midnight is counted in the mosque time zone, DST included', () {
    final schedule = MosqueSchedule.parse(body());
    // 22:00 UTC = 23:00 CET, one hour before Copenhagen midnight.
    expect(
      schedule.untilMosqueMidnight(DateTime.utc(2027, 3, 27, 22)),
      const Duration(hours: 1),
    );
    // Summer time: 21:30 UTC = 23:30 CEST.
    expect(
      schedule.untilMosqueMidnight(DateTime.utc(2027, 6, 1, 21, 30)),
      const Duration(minutes: 30),
    );
  });

  test('rejects malformed schedules', () {
    for (final bad in [
      body(id: 'Bad ID'),
      body(timezone: 'Invalid/Timezone'),
      body(timezone: ''),
      body(
        timetable: {
          '2027-02-29': ['04:51', '06:47', '13:21', '16:51', '19:52', '21:36'],
        },
      ),
      body(iqama: {'2027-04-31': {'fajr': '05:20'}}),
      body(
        timetable: {
          '2027-03-28': ['04:51'],
        },
      ),
      body(
        timetable: {
          '2027-03-28': ['4:51', '06:47', '13:21', '16:51', '19:52', '21:36'],
        },
      ),
      body(timetable: {}),
      body(
        iqama: {
          '2027-03-28': {'sunrise': '06:00'},
        },
      ),
      '[]',
    ]) {
      expect(
        () => MosqueSchedule.parse(bad),
        throwsFormatException,
        reason: bad,
      );
    }
  });

  test('accepts a real leap day', () {
    final schedule = MosqueSchedule.parse(body(timetable: {
      '2028-02-29': ['04:51', '06:47', '13:21', '16:51', '19:52', '21:36'],
    }));
    expect(schedule.day(DateTime(2028, 2, 29)), isNotNull);
  });

  test('fetch caches the schedule; 404 and foreign IDs are rejected', () async {
    final requested = <Uri>[];
    final client = MockClient((request) async {
      requested.add(request.url);
      return switch (request.url.pathSegments.last) {
        'fredericia' => http.Response(body(), 200),
        'other' => http.Response(body(), 200),
        _ => http.Response('', 404),
      };
    });
    final service = MyMosqueService(
      client: client,
      apiBase: Uri.parse('https://api.example.test/base'),
    );

    final (schedule, raw) = await service.fetch('fredericia');
    expect(schedule.city, 'Fredericia');
    expect(await MyMosqueService.cached(), (null, null));
    await MyMosqueService.save('fredericia', raw);
    expect(
      requested.single.toString(),
      'https://api.example.test/base/api/salahaldin/v1/schedules/fredericia',
    );
    final (id, cached) = await MyMosqueService.cached();
    expect(id, 'fredericia');
    expect(cached!.timezone, 'Europe/Copenhagen');

    await expectLater(service.fetch('missing'), throwsA(isA<MosqueNotFound>()));
    await expectLater(service.fetch('other'), throwsFormatException);
    expect(() => service.fetch('../admin'), throwsArgumentError);
    expect((await MyMosqueService.cached()).$1, 'fredericia');

    await MyMosqueService.clear();
    expect(await MyMosqueService.cached(), (null, null));
  });

  test('plain HTTP is refused except on localhost', () async {
    final client = MockClient((_) async => http.Response(body(), 200));
    await expectLater(
      MyMosqueService(
        client: client,
        apiBase: Uri.parse('http://example.test'),
      ).fetch('fredericia'),
      throwsStateError,
    );
    expect(
      (await MyMosqueService(
        client: client,
        apiBase: Uri.parse('http://localhost:8000'),
      ).fetch('fredericia')).$1.mosqueId,
      'fredericia',
    );
  });
}
