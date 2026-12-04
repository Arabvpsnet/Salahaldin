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

class _MyMosqueScreenState extends State<MyMosqueScreen> {
  late final MyMosqueService _service = widget.service ?? MyMosqueService();
  final _controller = TextEditingController();
  MosqueSchedule? _schedule;
  String? _message;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _restore();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _restore() async {
    final (id, schedule) = await MyMosqueService.cached();
    if (!mounted) return;
    setState(() {
      _controller.text = id ?? '';
      _schedule = schedule;
      _loading = id != null;
    });
    if (id != null) await _load(id, quiet: schedule != null);
  }

  Future<void> _load(String id, {bool quiet = false}) async {
    if (!MosqueSchedule.validId(id)) {
      setState(() => _message = 'my_mosque_invalid_id'.tr);
      return;
    }
    setState(() {
      _loading = true;
      _message = null;
    });
    try {
      final schedule = await _service.fetch(id);
      if (mounted) setState(() => _schedule = schedule);
    } on MosqueNotFound {
      if (mounted) setState(() => _message = 'my_mosque_not_found'.tr);
    } catch (_) {
      // Keep the cached schedule; say only that it may be out of date.
      if (mounted) {
        setState(
          () => _message = _schedule != null && quiet
              ? 'my_mosque_offline'.tr
              : 'my_mosque_error'.tr,
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _remove() async {
    await MyMosqueService.clear();
    if (!mounted) return;
    setState(() {
      _controller.clear();
      _schedule = null;
      _message = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final schedule = _schedule;
    final now = DateTime.now();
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
            for (final date in [now, now.add(const Duration(days: 1))])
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
