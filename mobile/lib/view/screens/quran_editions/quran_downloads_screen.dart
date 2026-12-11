import 'package:flutter/material.dart';
import 'package:salatime/data/model/response/sura_detile_model.dart';
import 'package:salatime/service/quran/quran_download_repository.dart';
import 'package:salatime/service/quran/quran_translation_repository.dart';
import 'package:salatime/view/screens/quran/widget/quran_translation_source_card.dart';
import 'package:salatime/view/screens/quran/widget/quran_translation_text.dart';
import 'package:shared_preferences/shared_preferences.dart';

class QuranDownloadsScreen extends StatefulWidget {
  const QuranDownloadsScreen({super.key, this.repository});
  final QuranDownloadRepository? repository;

  @override
  State<QuranDownloadsScreen> createState() => _QuranDownloadsScreenState();
}

class _QuranDownloadsScreenState extends State<QuranDownloadsScreen> {
  static const _autoKey = 'quran_download_auto_update_v1';
  late final _repository =
      widget.repository ?? QuranDownloadRepository.configured();
  Map<String, QuranPackDescriptor> _installed = {};
  QuranSignedCatalog? _catalog;
  bool _busy = false;
  bool _auto = false;
  bool _failed = false;
  String _query = '';

  bool get _ar => Localizations.localeOf(context).languageCode == 'ar';
  String _t(String ar, String en) => _ar ? ar : en;

  @override
  void initState() {
    super.initState();
    _refresh(initial: true);
  }

  Future<void> _refresh({bool initial = false}) async {
    final repo = _repository;
    if (repo == null || _busy) return;
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      if (initial) {
        _auto = (await SharedPreferences.getInstance()).getBool(_autoKey) ??
            false;
      }
      _installed = await repo.installed();
      _catalog = await repo.catalog();
      if (_auto) {
        for (final entry in _installed.entries) {
          final next = _catalog!.editions[entry.key];
          if (next != null &&
              compareQuranVersions(
                next.source.version,
                entry.value.source.version,
              ) > 0) {
            await repo.install(_catalog!, entry.key);
          }
        }
        _installed = await repo.installed();
      }
    } catch (_) {
      _failed = true;
      try {
        _installed = await repo.installed();
      } catch (_) {}
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _changeAuto(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_autoKey, enabled);
    if (!mounted) return;
    setState(() => _auto = enabled);
    if (enabled) await _refresh();
  }

  Future<void> _action(Future<void> Function() task) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      await task();
      _installed = await _repository!.installed();
    } catch (_) {
      _failed = true;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _open(String id) async {
    final repo = _repository!;
    QuranDownloadedPack? pack;
    await _action(() async {
      pack = await repo.read(id);
    });
    if (!mounted || pack == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _DownloadedReader(pack: pack!),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final repo = _repository;
    final catalog = _catalog;
    final all = {...?catalog?.editions, ..._installed};
    final query = _query.trim().toLowerCase();
    final entries = all.values.where((item) {
      final s = item.source;
      return '${s.title} ${s.languageCode} ${s.publisher}'
          .toLowerCase()
          .contains(query);
    }).toList()
      ..sort((a, b) => a.source.title.compareTo(b.source.title));

    return Scaffold(
      appBar: AppBar(
        title: Text(_t('مكتبة التنزيلات', 'Downloadable Quran editions')),
        actions: [
          IconButton(
            tooltip: _t('التحقق من التحديثات', 'Check for updates'),
            onPressed: repo == null || _busy ? null : () => _refresh(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: repo == null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(_t(
                  'لم يُفعّل مصدر التنزيلات الموثوق بعد. المكتبة الأساسية تعمل دون إنترنت.',
                  'The trusted download source is not configured. Bundled editions remain available offline.',
                )),
              ),
            )
          : Column(
              children: [
                SwitchListTile(
                  title: Text(_t('تحديث التنزيلات تلقائياً', 'Auto-update downloads')),
                  subtitle: Text(_t(
                    'عند فتح المكتبة، للإصدارات المحمّلة فقط',
                    'On opening the library, for installed editions only',
                  )),
                  value: _auto,
                  onChanged: _busy ? null : _changeAuto,
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: TextField(
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search),
                      hintText: _t('ابحث باللغة أو الناشر', 'Search by language or publisher'),
                    ),
                    onChanged: (value) => setState(() => _query = value),
                  ),
                ),
                if (_busy) const LinearProgressIndicator(),
                if (_failed)
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(_t(
                      'تعذر التحقق أو التنزيل. لم تُستبدل النسخة السليمة.',
                      'Verification or download failed. The last valid copy was retained.',
                    )),
                  ),
                Expanded(
                  child: entries.isEmpty
                      ? Center(child: Text(_t('لا توجد إصدارات', 'No editions')))
                      : ListView.builder(
                          itemCount: entries.length,
                          itemBuilder: (context, index) {
                            final item = entries[index];
                            final source = item.source;
                            final saved = _installed[item.id];
                            final remote = catalog?.editions[item.id];
                            final update = saved != null &&
                                remote != null &&
                                compareQuranVersions(
                                  remote.source.version,
                                  saved.source.version,
                                ) > 0;
                            final available = catalog != null && remote != null;
                            return Card(
                              margin: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 6,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    Text(source.title, style: Theme.of(context).textTheme.titleMedium),
                                    Text('${source.publisher} · ${source.languageCode} · ${source.version}'),
                                    Text(source.isTafsir ? _t('تفسير', 'Tafsir') : _t('ترجمة المعاني', 'Meaning translation')),
                                    Text('${(item.bytes / (1024 * 1024)).toStringAsFixed(1)} MB'),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 4,
                                      children: [
                                        if (saved != null)
                                          FilledButton.tonalIcon(
                                            onPressed: _busy ? null : () => _open(item.id),
                                            icon: const Icon(Icons.menu_book),
                                            label: Text(_t('قراءة', 'Read')),
                                          ),
                                        if (available && (saved == null || update))
                                          FilledButton.icon(
                                            onPressed: _busy
                                                ? null
                                                : () => _action(() => repo.install(catalog!, item.id)),
                                            icon: Icon(update ? Icons.update : Icons.download),
                                            label: Text(update ? _t('تحديث', 'Update') : _t('تنزيل', 'Download')),
                                          ),
                                        if (saved != null)
                                          TextButton(
                                            onPressed: _busy ? null : () => _action(() => repo.remove(item.id)),
                                            child: Text(_t('حذف التنزيل', 'Remove download')),
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
    );
  }
}

class _DownloadedReader extends StatefulWidget {
  const _DownloadedReader({required this.pack});
  final QuranDownloadedPack pack;

  @override
  State<_DownloadedReader> createState() => _DownloadedReaderState();
}

class _DownloadedReaderState extends State<_DownloadedReader> {
  int _surah = 1;
  late Future<SuraDetaileModel> _canonical = _load();

  Future<SuraDetaileModel> _load() =>
      QuranTranslationRepository.instance.loadSurah(_surah, languageCode: 'ar');

  @override
  Widget build(BuildContext context) {
    final source = widget.pack.descriptor.source;
    final ar = Localizations.localeOf(context).languageCode == 'ar';
    return Scaffold(
      appBar: AppBar(title: Text(source.title)),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: DropdownButton<int>(
              isExpanded: true,
              value: _surah,
              items: [
                for (var s = 1; s <= 114; s++)
                  DropdownMenuItem(value: s, child: Text('${ar ? 'السورة' : 'Surah'} $s')),
              ],
              onChanged: (s) {
                if (s == null) return;
                setState(() {
                  _surah = s;
                  _canonical = _load();
                });
              },
            ),
          ),
          Expanded(
            child: FutureBuilder<SuraDetaileModel>(
              future: _canonical,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                final model = snapshot.data;
                final translated = widget.pack.chapters[_surah]!;
                final verses = <PageVerses>[
                  for (final page in model?.data?.chapterInfo ?? <ChapterInfo>[])
                    ...?page.pageVerses,
                ];
                if (model == null ||
                    verses.length != translated.length ||
                    verses.asMap().entries.any((entry) =>
                        entry.value.chapterId != _surah ||
                        entry.value.versesNumber != entry.key + 1)) {
                  return Center(child: Text(ar ? 'تعذر التحقق من الآيات' : 'Unable to verify verse alignment'));
                }
                return ListView.builder(
                  key: ValueKey(_surah),
                  itemCount: verses.length + 1,
                  itemBuilder: (context, index) {
                    if (index == 0) {
                      return QuranTranslationSourceCard(source: source);
                    }
                    final verse = verses[index - 1];
                    final text = translated[index - 1];
                    return Card(
                      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SelectableText(
                              verse.arabicName ?? '',
                              textDirection: TextDirection.rtl,
                              style: const TextStyle(fontFamily: 'AmiriQuran', fontSize: 26, height: 2),
                            ),
                            Text('${ar ? 'الآية' : 'Ayah'} $index'),
                            const Divider(),
                            QuranTranslationText(
                              text: text.translation,
                              footnotes: text.footnotes,
                              languageCode: source.languageCode,
                              fontSize: 19,
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
