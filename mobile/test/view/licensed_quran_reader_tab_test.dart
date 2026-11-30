import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:salatime/service/quran/licensed_quran_repository.dart';
import 'package:salatime/view/base/tabbar_button.dart';
import 'package:salatime/view/screens/quran/licensed_quran_reader_tab.dart';

class ControlledRepository extends LicensedQuranRepository {
  final requests = <String, Completer<List<String>>>{};

  @override
  Future<List<String>> read(int surah, String id) =>
      (requests['$id:$surah'] ??= Completer<List<String>>()).future;
}

void main() {
  testWidgets(
    'edition and surah changes hide old verses until loading completes',
    (tester) async {
      final repository = ControlledRepository();
      String? selectedEdition;
      Widget reader(int surah) => MaterialApp(
        locale: const Locale('en'),
        home: Scaffold(
          body: LicensedQuranReaderTab(
            surahNumber: surah,
            repository: repository,
            selectedEdition: selectedEdition,
            onEditionChanged: (id) => selectedEdition = id,
          ),
        ),
      );
      await tester.pumpWidget(reader(1));
      repository.requests['en.sahih:1']!.complete(['First edition verse']);
      await tester.pump();
      await tester.pump();
      expect(find.text('First edition verse'), findsOneWidget);

      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pickthall').last);
      await tester.pump();
      expect(find.text('First edition verse'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      repository.requests['en.pickthall:1']!.complete(['Pickthall verse']);
      await tester.pumpAndSettle();
      expect(find.text('Pickthall verse'), findsOneWidget);

      await tester.pumpWidget(reader(2));
      expect(find.text('Pickthall verse'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      repository.requests['en.pickthall:2']!.complete(['Second surah verse']);
      await tester.pumpAndSettle();
      expect(find.text('Second surah verse'), findsOneWidget);

      // The parent survives while the loading indicator disposes the tab view.
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(reader(3));
      expect(selectedEdition, 'en.pickthall');
      expect(repository.requests.containsKey('en.sahih:3'), isFalse);
      repository.requests['en.pickthall:3']!.complete([
        'Retained edition verse',
      ]);
      await tester.pumpAndSettle();
      expect(find.text('Retained edition verse'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  for (final width in [320.0, 768.0]) {
    testWidgets('scrollable Quran tab labels remain finite at width $width', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(Size(width, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        GetMaterialApp(
          home: Scaffold(
            body: Directionality(
              textDirection: TextDirection.rtl,
              child: DefaultTabController(
                length: 3,
                child: Builder(
                  builder: (context) => TabBar(
                    isScrollable: true,
                    tabs: [
                      tabBarButton('العربية', context, expand: false),
                      tabBarButton('الآيات والترجمة', context, expand: false),
                      const Tab(text: 'التفسير والترجمات'),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      for (final text in ['العربية', 'الآيات والترجمة', 'التفسير والترجمات']) {
        expect(tester.getSize(find.text(text)).width.isFinite, isTrue);
      }
    });
  }
}
