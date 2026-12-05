import 'dart:async';
import 'package:salatime/service/preference_cloud_sync.dart';
import 'package:salatime/service/reading/reading_progress_service.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:salatime/controller/home_layout_controller.dart';
import 'package:salatime/helper/theme_helper.dart';
import 'package:salatime/service/first_launch_setup_service.dart';
import 'package:salatime/service/analytics/app_analytics_service.dart';
import 'package:salatime/service/analytics/analytics_navigator_observer.dart';
import 'package:salatime/util/app_constants.dart';

import 'controller/internet_check_controller.dart';
import 'controller/localization_controller.dart';
import 'controller/theme_controller.dart';
import 'helper/audio_service_helper.dart';
import 'helper/get_di.dart' as di;
import 'helper/prayer_time_startup.dart';
import 'helper/route_helper.dart';
import 'util/messages.dart';
import 'view/screens/location/background_location_screen.dart';
import 'view/base/app_system_ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

  await _bootstrapApp();
}

Future<void> _bootstrapApp() async {
  // Initialize the AudioHandler
  await AudioServiceHelper.init();
  Map<String, Map<String, String>> languages = await di.init();
  final preferences = await SharedPreferences.getInstance();
  final initialRoute = FirstLaunchSetupService(preferences).shouldShow
      ? RouteHelper.firstLaunchSetup
      : await BackgroundLocationScreen.shouldShow()
      ? RouteHelper.backgroundLocation
      : RouteHelper.bottomNavbar;
  if (initialRoute == RouteHelper.bottomNavbar) {
    await PrayerTimeStartup.restore();
  }
  final app = MyApp(languages: languages, initialRoute: initialRoute);
  runApp(app);
  // Optional Analytics initialization never delays the first prayer screen.
  unawaited(AppAnalyticsService.instance.initialize());
  // Account/cloud failures never block offline prayer times or onboarding.
  unawaited(PreferenceCloudSync.instance.initialize().catchError((_) {}));
  unawaited(ReadingProgressService.instance.initialize().catchError((_) {}));
}

class MyApp extends StatelessWidget {
  final Map<String, Map<String, String>> languages;
  final String initialRoute;
  MyApp({super.key, required this.languages, required this.initialRoute});

  final InternetController internetController = Get.find<InternetController>();
  final AnalyticsNavigatorObserver _analyticsObserver =
      AnalyticsNavigatorObserver();

  @override
  Widget build(BuildContext context) {
    return GetBuilder<ThemeController>(
      builder: (themeController) {
        return GetBuilder<LocalizationController>(
          builder: (localizeController) {
            return GetX<HomeLayoutController>(
              builder: (layoutController) {
                return GetMaterialApp(
                  title: AppConstants.APP_NAME,
                  debugShowCheckedModeBanner: false,
                  navigatorKey: Get.key,
                  theme: getAppTheme(themeController.darkTheme),
                  locale: localizeController.locale,
                  localizationsDelegates: GlobalMaterialLocalizations.delegates,
                  supportedLocales: AppConstants.languages
                      .map(
                        (language) => Locale(
                          language.languageCode!,
                          language.countryCode,
                        ),
                      )
                      .toList(),
                  initialRoute: initialRoute,
                  getPages: RouteHelper.routes,
                  navigatorObservers: [_analyticsObserver],
                  defaultTransition: Transition.topLevel,
                  translations: Messages(languages: languages),
                  fallbackLocale: Locale(
                    AppConstants.languages[0].languageCode!,
                    AppConstants.languages[0].countryCode,
                  ),
                  transitionDuration: const Duration(milliseconds: 500),
                  builder: (context, child) {
                    return AppSystemUi(child: child!);
                  },
                );
              },
            );
          },
        );
      },
    );
  }
}
