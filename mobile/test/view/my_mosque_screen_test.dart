import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:salatime/services/my_mosque_service.dart';
import 'package:salatime/view/screens/my_mosque/my_mosque_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../service/my_mosque_service_test.dart' show body;

void main() {
  testWidgets('removing during a refresh is not undone by the late response', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      MyMosqueService.idKey: 'fredericia',
      MyMosqueService.scheduleKey: body(),
    });
    final response = Completer<http.Response>();
    final service = MyMosqueService(
      client: MockClient((_) => response.future),
      apiBase: Uri.parse('https://api.example.test'),
    );
    await tester.pumpWidget(
      GetMaterialApp(home: MyMosqueScreen(service: service)),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('remove'), findsOneWidget);

    await tester.tap(find.text('remove'));
    await tester.pump();
    response.complete(http.Response(body(), 200));
    await tester.pump();
    await tester.pump();

    expect(await MyMosqueService.cached(), (null, null));
    expect(find.text('remove'), findsNothing);
    expect(find.textContaining('Fredericia'), findsNothing);
  });
}
