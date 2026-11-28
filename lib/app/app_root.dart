import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/routing/app_router.dart';
import '../core/theme/app_theme.dart';
import '../core/theme/dynamic_color_scheme.dart';
import '../state/app_settings_controller.dart';
import 'package:dynamic_color/dynamic_color.dart';
import '../state/dynamic_color_controller.dart';
import '../features/settings/update_navigation.dart';

class AppRoot extends ConsumerWidget {
  const AppRoot({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settingsAsync = ref.watch(appSettingsControllerProvider);
    final themeMode = settingsAsync.asData?.value.themeMode ?? ThemeMode.system;
    final router = ref.watch(appRouterProvider);

    return DynamicColorBuilder(
      builder: (lightDynamic, darkDynamic) {
        final enabled = ref.watch(dynamicColorsControllerProvider);
        return UpdateNavigation(
          onOpen: () => router.go('/settings/updates'),
          child: MaterialApp.router(
            debugShowCheckedModeBanner: false,
            title: 'HIDWiggle',
            theme: AppTheme.light(
              dynamicScheme: enabled ? toFlutterColorScheme(lightDynamic) : null,
            ),
            darkTheme: AppTheme.dark(
              dynamicScheme: enabled ? toFlutterColorScheme(darkDynamic) : null,
            ),
            themeMode: themeMode,
            routerConfig: router,
          ),
        );
      },
    );
  }
}
