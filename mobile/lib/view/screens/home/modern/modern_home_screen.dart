import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:salatime/controller/package_prayer_time_controller.dart';
import 'package:salatime/theme/modern_light_theme.dart';
import 'package:salatime/util/dimensions.dart';
import 'package:salatime/view/screens/daily/daily_verse_card.dart';
import 'package:salatime/view/screens/denmark/danish_library_screen.dart';
import 'package:salatime/view/screens/home/modern/widget/modern_daily_hadith_card.dart';
import 'package:salatime/view/screens/home/modern/widget/modern_prayer_dashboard.dart';
import 'package:salatime/view/screens/home/modern/widget/modern_quran_reading_card.dart';

class ModernHomeScreen extends StatelessWidget {
  const ModernHomeScreen({super.key});

  static const _cards = <Widget>[
    DanishLibraryEntry(),
    ModernQuranReadingCard(),
    DailyVerseCard(),
    ModernDailyHadithCard(),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: theme.brightness == Brightness.dark
          ? theme.scaffoldBackgroundColor
          : AppColorModern.scaffoldBackground,
      body: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth.clamp(0.0, 1400.0).toDouble();
            final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
            final wide = width >= 840 * scale.clamp(1.0, 1.6);
            const padding = Dimensions.PADDING_SIZE_DEFAULT;
            return Center(
              child: SizedBox(
                width: width,
                child: CustomScrollView(
                  slivers: [
                    SliverToBoxAdapter(
                      child: wide
                          ? Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(flex: 6, child: _prayers()),
                                Expanded(
                                  flex: 5,
                                  child: Padding(
                                    padding: const EdgeInsets.all(padding),
                                    child: Column(
                                      children: [
                                        for (final card in _cards) ...[
                                          RepaintBoundary(child: card),
                                          const SizedBox(height: padding),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            )
                          : _prayers(),
                    ),
                    if (!wide)
                      SliverPadding(
                        padding: const EdgeInsets.all(padding),
                        sliver: SliverList.builder(
                          itemCount: _cards.length,
                          itemBuilder: (context, index) => Padding(
                            padding: const EdgeInsets.only(bottom: padding),
                            child: RepaintBoundary(child: _cards[index]),
                          ),
                        ),
                      ),
                    const SliverToBoxAdapter(
                      child: SizedBox(height: Dimensions.PADDING_SIZE_LARGE * 2),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  // Keep the remaining home screen usable while prayer times are loading.
  // Prayer controller updates do not rebuild or block the resource library.
  Widget _prayers() => GetBuilder<PrayerTimeController>(
    builder: (controller) {
      final loading = controller.isprayerTimeLoading.value &&
          controller.prayerTimeModel == null;
      if (loading) {
        return Padding(
          padding: const EdgeInsets.all(Dimensions.PADDING_SIZE_DEFAULT),
          child: Card(
            elevation: 0,
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('next_prayer'.tr,
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 16),
                  const LinearProgressIndicator(),
                ],
              ),
            ),
          ),
        );
      }
      return RepaintBoundary(
        child: ModernPrayerDashboard(prayerTimeController: controller),
      );
    },
  );
}
