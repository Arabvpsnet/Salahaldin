import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:salatime/helper/route_helper.dart';
import 'package:url_launcher/url_launcher.dart';

/// Local catalogue only: no tracking, remote HTML, or background requests.
/// The original publisher supplies the religious content.
class DanishResource {
  const DanishResource(this.title, this.publisher, this.description, this.category, this.url);
  final String title;
  final String publisher;
  final String description;
  final String category;
  final String url;
}

const danishResources = [
  DanishResource('Den klare Koran', 'Tronen · Amer Majid',
      'Læs og lyt til Koranens betydning på dansk.', 'Koran',
      'https://tronen.dk/laes/'),
  DanishResource('Koranen for begyndere – del 29', 'IslamHouse · Mohamed Attia Sharak',
      'Dansk oversættelse og forklaring af den 29. del.', 'Koran',
      'https://islamhouse.com/da/books/2829466/'),
  DanishResource('Muslimens Fæstning', 'IslamHouse · Saeed al-Qahtani',
      'Adhkār og duā fra Koranen og Sunnah på dansk.', 'Bøn og duā',
      'https://islamhouse.com/da/books/2846943'),
  DanishResource('Lynintro til bøn', 'Dansk Islamisk Center',
      'Dansksproget introduktion til bøn og undervisning.', 'Bøn og duā',
      'https://dicenter.dk/undervisning-kurser/lynintro-til-boen/'),
  DanishResource('Islamiske bøger på dansk', 'IslamHouse',
      'Bøger og undervisningsmateriale fra navngivne udgivere.', 'Læring',
      'https://islamhouse.com/da/books/da/1'),
  DanishResource('Lynintro til Islam', 'Dansk Islamisk Center',
      'Introduktion til islam med undervisning på dansk.', 'Læring',
      'https://dicenter.dk/undervisning-kurser/lynintro-til-islam/'),
  DanishResource('Kurser på dansk', 'ICEL',
      'Undervisning om tro, bøn og muslimsk hverdagsliv.', 'Læring',
      'https://icel.dk/kurser/'),
  DanishResource('Dansk Islamisk Center', 'DIC',
      'Dansksprogede fredagsprædikener og fællesskab.', 'Moskéer',
      'https://dicenter.dk/om-dic/'),
  DanishResource('Imam Malik Instituttet', 'Imam Malik Instituttet',
      'Moskéens undervisning og lokale aktiviteter.', 'Moskéer',
      'https://imammalik.dk/'),
  DanishResource('Trossamfundsregistret', 'Sundheds- og Kirkeministeriet',
      'Officielt register over anerkendte trossamfund; ikke en religiøs godkendelse.', 'Moskéer',
      'https://www.skim.dk/andre-trossamfund/adgang-til-trossamfundsregistret'),
];

class DanishLibraryEntry extends StatelessWidget {
  const DanishLibraryEntry({super.key});

  @override
  Widget build(BuildContext context) {
    final language = Get.locale?.languageCode;
    final title = language == 'ar'
        ? 'الإسلام في الدنمارك'
        : language == 'da' ? 'Islam i Danmark' : 'Islam in Denmark';
    final subtitle = language == 'ar'
        ? 'القرآن والأذكار والتعليم باللغة الدنماركية'
        : 'Koran · Duā · Undervisning · Moskéer';
    final theme = Theme.of(context);
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: theme.colorScheme.primaryContainer,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        leading: Icon(Icons.public, color: theme.colorScheme.onPrimaryContainer),
        title: Text(title, style: theme.textTheme.titleMedium?.copyWith(
          color: theme.colorScheme.onPrimaryContainer, fontWeight: FontWeight.w700)),
        subtitle: Text(subtitle, style: TextStyle(color: theme.colorScheme.onPrimaryContainer)),
        trailing: Icon(Icons.chevron_right, color: theme.colorScheme.onPrimaryContainer),
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => const DanishLibraryScreen(),
        )),
      ),
    );
  }
}

class DanishLibraryScreen extends StatefulWidget {
  const DanishLibraryScreen({super.key});

  @override
  State<DanishLibraryScreen> createState() => _DanishLibraryScreenState();
}

class _DanishLibraryScreenState extends State<DanishLibraryScreen> {
  String _category = 'Alle';
  String _search = '';

  Future<void> _open(DanishResource resource) async {
    final uri = Uri.parse(resource.url);
    // URLs come exclusively from the built-in, publisher-reviewed link list.
    if (uri.scheme != 'https' || uri.userInfo.isNotEmpty) return;
    var opened = false;
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      // The resource remains available in the local directory.
    }
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Linket kunne ikke åbnes. Prøv igen senere.'),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final resources = danishResources.where((item) {
      final match = _category == 'Alle' || _category == item.category;
      return match && '${item.title} ${item.publisher} ${item.description}'
          .toLowerCase().contains(_search.toLowerCase().trim());
    }).toList(growable: false);
    return Scaffold(
      appBar: AppBar(title: const Text('Islam i Danmark')),
      body: Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 850),
            child: CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primaryContainer,
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Din muslimske hverdag', style: theme.textTheme.headlineSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: theme.colorScheme.onPrimaryContainer,
                                )),
                                const SizedBox(height: 8),
                                Text('Find islamisk viden på dansk hos de originale udgivere.',
                                  style: TextStyle(color: theme.colorScheme.onPrimaryContainer)),
                                const SizedBox(height: 16),
                                FilledButton.tonalIcon(
                                  onPressed: () => Get.toNamed(RouteHelper.nearByMosque),
                                  icon: const Icon(Icons.location_on_outlined),
                                  label: const Text('Find en moské'),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        TextField(
                          onChanged: (value) => setState(() => _search = value),
                          decoration: const InputDecoration(
                            prefixIcon: Icon(Icons.search),
                            labelText: 'Søg efter emne eller udgiver',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            for (final category in ['Alle', 'Koran', 'Bøn og duā', 'Læring', 'Moskéer'])
                              ChoiceChip(
                                label: Text(category),
                                selected: _category == category,
                                onSelected: (_) => setState(() => _category = category),
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text('Kilderne åbnes hos udgiveren. Kontrollér forfatter og faglig vejledning; der kan være forskellige religiøse fortolkninger.',
                          style: theme.textTheme.bodySmall),
                      ],
                    ),
                  ),
                ),
                if (resources.isEmpty)
                  const SliverToBoxAdapter(child: Padding(
                    padding: EdgeInsets.all(20), child: Text('Ingen resultater.'),
                  )),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  sliver: SliverList.builder(
                    itemCount: resources.length,
                    itemBuilder: (context, index) {
                      final resource = resources[index];
                      return Card(
                        elevation: 0,
                        margin: const EdgeInsets.only(bottom: 8),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                          side: BorderSide(color: theme.dividerColor),
                        ),
                        child: ListTile(
                          contentPadding: const EdgeInsets.all(16),
                          title: Text(resource.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text('${resource.publisher}\n${resource.description}\n${Uri.parse(resource.url).host}'),
                          ),
                          trailing: const Icon(Icons.open_in_new),
                          onTap: () => _open(resource),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
