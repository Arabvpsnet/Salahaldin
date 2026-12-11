import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

import '../helper/prayer_time_zones.dart';
import '../util/app_constants.dart';

/// One mosque's approved timetable, as published by the admin panel.
/// Times are local civil times of [timezone]; no DST shift is applied here.
class MosqueSchedule {
  const MosqueSchedule({
    required this.mosqueId,
    required this.city,
    required this.timezone,
    required this.timetable,
    required this.dailyIqama,
  });

  static const prayers = ['fajr', 'sunrise', 'dhuhr', 'asr', 'magrib', 'isha'];
  static const _iqamaKeys = ['fajr', 'dhuhr', 'asr', 'maghrib', 'isha'];
  static final _id = RegExp(r'^[a-z0-9-]{1,64}$');
  static final _day = RegExp(r'^\d{4}-\d{2}-\d{2}$');
  static final _time = RegExp(r'^([01]\d|2[0-3]):[0-5]\d$');

  final String mosqueId;
  final String city;
  final String timezone;
  final Map<String, List<String>> timetable;
  final Map<String, Map<String, String>> dailyIqama;

  static bool validId(String id) => _id.hasMatch(id);

  static bool _validDay(String day) {
    if (!_day.hasMatch(day)) return false;
    final parsed = DateTime.tryParse('${day}T00:00:00Z');
    return parsed != null && parsed.year > 0 && dayKey(parsed) == day;
  }

  factory MosqueSchedule.parse(String body) {
    final data = jsonDecode(body);
    if (data is! Map ||
        data['schemaVersion'] != 1 ||
        data['mosqueId'] is! String ||
        !validId(data['mosqueId'] as String) ||
        data['city'] is! String ||
        (data['city'] as String).trim().isEmpty ||
        data['timezone'] is! String ||
        data['timetable'] is! Map) {
      throw const FormatException('Invalid mosque schedule');
    }
    try {
      PrayerTimeZones.location(data['timezone'] as String);
    } catch (_) {
      throw const FormatException('Invalid mosque timezone');
    }
    final timetable = <String, List<String>>{};
    (data['timetable'] as Map).forEach((day, times) {
      if (day is! String ||
          !_validDay(day) ||
          times is! List ||
          times.length != 6 ||
          times.any((t) => t is! String || !_time.hasMatch(t))) {
        throw const FormatException('Invalid mosque timetable');
      }
      timetable[day] = List.unmodifiable(times.cast<String>());
    });
    final iqama = <String, Map<String, String>>{};
    final rawIqama = data['dailyIqama'] ?? const {};
    if (rawIqama is! Map) throw const FormatException('Invalid iqama');
    rawIqama.forEach((day, values) {
      if (day is! String || !_validDay(day) || values is! Map) {
        throw const FormatException('Invalid iqama');
      }
      final row = <String, String>{};
      values.forEach((prayer, time) {
        if (!_iqamaKeys.contains(prayer) ||
            time is! String ||
            !_time.hasMatch(time)) {
          throw const FormatException('Invalid iqama');
        }
        row[prayer as String] = time;
      });
      iqama[day] = Map.unmodifiable(row);
    });
    if (timetable.isEmpty) throw const FormatException('Empty timetable');
    return MosqueSchedule(
      mosqueId: data['mosqueId'] as String,
      city: (data['city'] as String).trim(),
      timezone: data['timezone'] as String,
      timetable: Map.unmodifiable(timetable),
      dailyIqama: Map.unmodifiable(iqama),
    );
  }

  static String dayKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  /// The mosque's civil date now, so a phone in another zone sees the right day.
  DateTime mosqueToday([DateTime? now]) {
    final instant = now ?? DateTime.now();
    try {
      final local = tz.TZDateTime.from(
        instant,
        PrayerTimeZones.location(timezone),
      );
      return DateTime(local.year, local.month, local.day);
    } catch (_) {
      return DateTime(instant.year, instant.month, instant.day);
    }
  }

  /// Time left until the mosque's next local midnight, when "today" changes.
  Duration untilMosqueMidnight([DateTime? now]) {
    final instant = now ?? DateTime.now();
    try {
      final location = PrayerTimeZones.location(timezone);
      final local = tz.TZDateTime.from(instant, location);
      final next = tz.TZDateTime(
        location,
        local.year,
        local.month,
        local.day + 1,
      );
      return next.difference(local);
    } catch (_) {
      final next = DateTime(instant.year, instant.month, instant.day + 1);
      return next.difference(instant);
    }
  }

  /// Times for the six [prayers] plus fixed iqama per prayer, or null.
  List<({String prayer, String time, String? iqama})>? day(DateTime date) {
    final key = dayKey(date);
    final times = timetable[key];
    if (times == null) return null;
    final iqama = dailyIqama[key] ?? const {};
    return [
      for (var i = 0; i < prayers.length; i++)
        (
          prayer: prayers[i],
          time: times[i],
          // The schedule contract spells it "maghrib"; the app's label key is "magrib".
          iqama: iqama[prayers[i] == 'magrib' ? 'maghrib' : prayers[i]],
        ),
    ];
  }
}

/// Opt-in link between the phone and one mosque's published schedule.
class MyMosqueService {
  MyMosqueService({http.Client? client, Uri? apiBase})
    : _client = client,
      _apiBase = apiBase ?? Uri.parse(AppConstants.BASE_URL);

  static const idKey = 'my_mosque_id_v1';
  static const scheduleKey = 'my_mosque_schedule_v1';
  static const maxBytes = 2 * 1024 * 1024;

  final http.Client? _client;
  final Uri _apiBase;

  /// Downloads and validates; call [save] to keep it. Saving is separate so a
  /// caller can drop a response that arrives after the user removed the link.
  Future<(MosqueSchedule, String)> fetch(String mosqueId) async {
    if (!MosqueSchedule.validId(mosqueId)) {
      throw ArgumentError.value(mosqueId, 'mosqueId');
    }
    if (_apiBase.scheme != 'https' &&
        !(_apiBase.scheme == 'http' &&
            (_apiBase.host == 'localhost' || _apiBase.host == '127.0.0.1'))) {
      throw StateError('HTTPS required');
    }
    final base = _apiBase.path.endsWith('/')
        ? _apiBase
        : _apiBase.replace(path: '${_apiBase.path}/');
    final request = http.Request(
      'GET',
      base.resolve('api/salahaldin/v1/schedules/$mosqueId'),
    )..followRedirects = false;
    final client = _client ?? http.Client();
    try {
      final response = await client
          .send(request)
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 404) throw const MosqueNotFound();
      if (response.statusCode != 200) {
        throw StateError('Schedule HTTP ${response.statusCode}');
      }
      final bytes = <int>[];
      await for (final chunk in response.stream.timeout(
        const Duration(seconds: 15),
      )) {
        if (chunk.length > maxBytes - bytes.length) {
          throw StateError('Schedule too large');
        }
        bytes.addAll(chunk);
      }
      final body = utf8.decode(bytes);
      final schedule = MosqueSchedule.parse(body);
      if (schedule.mosqueId != mosqueId) {
        throw const FormatException('Schedule belongs to another mosque');
      }
      return (schedule, body);
    } finally {
      if (_client == null) client.close();
    }
  }

  static Future<void> save(String mosqueId, String body) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(scheduleKey, body);
    await prefs.setString(idKey, mosqueId);
  }

  static Future<(String?, MosqueSchedule?)> cached() async {
    final prefs = await SharedPreferences.getInstance();
    final id = prefs.getString(idKey);
    final body = prefs.getString(scheduleKey);
    if (id == null || body == null) return (id, null);
    try {
      final schedule = MosqueSchedule.parse(body);
      return (id, schedule.mosqueId == id ? schedule : null);
    } on FormatException {
      return (id, null);
    }
  }

  static Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(idKey);
    await prefs.remove(scheduleKey);
  }
}

class MosqueNotFound implements Exception {
  const MosqueNotFound();
}
