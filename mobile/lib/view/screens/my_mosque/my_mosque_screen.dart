import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../services/my_mosque_service.dart';

/// Opt-in: the user types the mosque ID their mosque gave them and sees the
/// mosque's approved times. The last schedule stays available offline.
class MyMosqueScreen extends StatefulWidget {
  const MyMosqueScreen({super.key, this.service});

  final MyMosqueService? service;

  @override
  State<MyMosqueScreen> createState() => _MyMosqueScreenState();
}

class _MyMosqueScreenState extends State<MyMosqueScreen>
    with WidgetsBindingObserver {
  late final MyMosqueService _service = widget.service ?? MyMosqueService();
  final _controller = TextEditingController();
  MosqueSchedule? _schedule;
  String? _message;
  bool _loading = true;
  // Bumped by every load and by remove; a response from an older load is dropped.
  int _generation = 0;
  // Rebuilds at the mosque's midnight so the cards move to the new day.
  Timer? _midnight;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _restore();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _midnight?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Timers do not fire while the app is suspended; re-read the date on return.
    if (state == AppLifecycleState.resumed) _refreshDay();
  }

  void _refreshDay() {
    _midnight?.cancel();
    final schedule = _schedule;
    if (schedule == null || !mounted) return;
    _midnight = Timer(
      schedule.untilMosqueMidnight() + const Duration(seconds: 1),
      _refreshDay,
    );
    setState(() {});
  }

  Future<void> _restore() async {
    final (id, schedule) = await MyMosqueService.cached();
    if (!mounted) return;
    setState(() {
      _controller.text = id ?? '';
      _schedule = schedule;
      _loading = id != null;
    });
    _refreshDay();
    if (id != null) await _load(id, quiet: schedule != null);
  }

  Future<void> _load(String id, {bool quiet = false}) async {
    if (!MosqueSchedule.validId(id)) {
      setState(() => _message = 'my_mosque_invalid_id'.tr);
      return;
    }
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _message = null;
    });
    try {
      final (schedule, body) = await _service.fetch(id);
      if (!mounted || generation != _generation) return;
      await MyMosqueService.save(id, body);
      if (mounted && generation == _generation) {
        _schedule = schedule;
        _refreshDay();
      }
    } on MosqueNotFound {
      if (mounted && generation == _generation) {
        setState(() => _message = 'my_mosque_not_found'.tr);
      }
    } catch (_) {
      // Keep the cached schedule; say only that it may be out of date.
      if (mounted && generation == _generation) {
        setState(
          () => _message = _schedule != null && quiet
              ? 'my_mosque_offline'.tr
              : 'my_mosque_error'.tr,
        );
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _remove() async {
    _generation++;
    _midnight?.cancel();
    await MyMosqueService.clear();
    if (!mounted) return;
    setState(() {
      _loading = false;
      _controller.clear();
      _schedule = null;
      _message = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final schedule = _schedule;
    final today = schedule?.mosqueToday();
    return Scaffold(
      appBar: AppBar(title: Text('my_mosque_title'.tr)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('my_mosque_intro'.tr),
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            decoration: InputDecoration(
              labelText: 'my_mosque_id_hint'.tr,
              border: const OutlineInputBorder(),
            ),
            autocorrect: false,
            textInputAction: TextInputAction.done,
            onSubmitted: (v) => _load(v.trim().toLowerCase()),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  onPressed: _loading
                      ? null
                      : () => _load(_controller.text.trim().toLowerCase()),
                  child: Text('save'.tr),
                ),
              ),
              if (schedule != null) ...[
                const SizedBox(width: 12),
                OutlinedButton(onPressed: _remove, child: Text('remove'.tr)),
              ],
            ],
          ),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            ),
          if (_message != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                _message!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          if (schedule != null) ...[
            const SizedBox(height: 16),
            Text(
              '${schedule.city} · ${schedule.timezone}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            for (final date in [
              today!,
              DateTime(today.year, today.month, today.day + 1),
            ])
              _DayCard(date: date, rows: schedule.day(date)),
          ],
        ],
      ),
    );
  }
}

class _DayCard extends StatelessWidget {
  const _DayCard({required this.date, required this.rows});

  final DateTime date;
  final List<({String prayer, String time, String? iqama})>? rows;

  @override
  Widget build(BuildContext context) {
    final rows = this.rows;
    return Card(
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              MosqueSchedule.dayKey(date),
              style: Theme.of(context).textTheme.titleSmall,
            ),
            if (rows == null)
              Text('my_mosque_no_day'.tr)
            else
              for (final row in rows)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(row.prayer.tr),
                  subtitle: row.iqama == null
                      ? null
                      : Text('${'my_mosque_iqama'.tr} ${row.iqama}'),
                  trailing: Text(
                    row.time,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
          ],
        ),
      ),
    );
  }
}
