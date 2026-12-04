import 'dart:async';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  // The host test runner does not run the Android plugin registrant.
  AndroidFlutterLocalNotificationsPlugin.registerWith();
  await testMain();
}
