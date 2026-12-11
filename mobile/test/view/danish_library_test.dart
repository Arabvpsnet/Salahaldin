import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salatime/view/screens/denmark/danish_library_screen.dart';

void main() {
  test('Danish directory has unique HTTPS publisher links', () {
    expect(danishResources.length, 10);
    final urls = <String>{};
    for (final resource in danishResources) {
      final uri = Uri.parse(resource.url);
      expect(uri.scheme, 'https');
      expect(uri.userInfo, isEmpty);
      expect(urls.add(resource.url), isTrue);
      expect(resource.publisher, isNotEmpty);
      expect(resource.description, isNotEmpty);
    }
  });

  testWidgets('Danish library filters sources without a network request', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: DanishLibraryScreen()));
    expect(find.text('Islam i Danmark'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Amer Majid');
    await tester.pumpAndSettle();
    expect(find.text('Den klare Koran'), findsOneWidget);
    expect(find.text('Muslimens Fæstning'), findsNothing);
    await tester.enterText(find.byType(TextField), 'nonexistent edition');
    await tester.pumpAndSettle();
    expect(find.text('Ingen resultater.'), findsOneWidget);
  });
}
