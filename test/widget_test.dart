import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:hid_wiggle/core/models/app_settings.dart';
import 'package:hid_wiggle/core/models/jiggle_config.dart';
import 'package:hid_wiggle/core/models/time_window.dart';
import 'package:hid_wiggle/core/platform/gadget_providers.dart';
import 'package:hid_wiggle/core/services/preferences_repository.dart';
import 'package:hid_wiggle/core/theme/app_theme.dart';
import 'package:hid_wiggle/features/dashboard/dashboard_page.dart';
import 'package:hid_wiggle/features/modes/movement_controls.dart';
import 'package:hid_wiggle/features/modes/movement_preview.dart';
import 'package:hid_wiggle/features/modes/pattern_catalog.dart';
import 'package:hid_wiggle/features/modes/pattern_detail_page.dart';
import 'package:hid_wiggle/features/modes/modes_list_page.dart';
import 'package:hid_wiggle/features/settings/settings_page.dart';
import 'package:hid_wiggle/features/test_mode/test_mode_page.dart';
import 'package:hid_wiggle/state/scheduler_enforcement_provider.dart';
import 'support/fakes.dart';

void main() {
  late MemoryPreferences preferences;
  late FakeChannel channel;
  setUpAll(() async {
    final artifacts = File(Platform.resolvedExecutable).parent.parent.parent;
    for (final entry in {
      'Roboto': 'Roboto-Regular.ttf',
      'MaterialIcons': 'MaterialIcons-Regular.otf',
    }.entries) {
      final font = File('${artifacts.path}/material_fonts/${entry.value}');
      if (await font.exists())
        await (FontLoader(
          entry.key,
        )..addFont(font.readAsBytes().then(ByteData.sublistView))).load();
    }
  });
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    preferences = MemoryPreferences(
      await SharedPreferences.getInstance(),
      AppSettings.defaults(),
    );
    channel = FakeChannel();
  });

  Future<void> screen(
    WidgetTester tester,
    Widget page, {
    Size size = const Size(375, 812),
    double scale = 1,
    bool dark = true,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          preferencesRepositoryProvider.overrideWith(
            (ref) async => preferences,
          ),
          gadgetChannelProvider.overrideWithValue(channel),
          schedulerDeviceSignalsProvider.overrideWithValue(
            const SchedulerDeviceSignals(
              supported: true,
              screenOff: false,
              charging: false,
              batteryLow: false,
            ),
          ),
        ],
        child: MaterialApp(
          theme: dark ? AppTheme.dark() : AppTheme.light(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: RepaintBoundary(key: const ValueKey('capture'), child: page),
        ),
      ),
    );
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> capture(WidgetTester tester, String name) async {
    await tester.pump();
    await tester.runAsync(() async {
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(const ValueKey('capture')),
      );
      final image = await boundary.toImage();
      final raw = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
      // Empty body space must remain pure black, not a tinted Material surface.
      if (name.contains('dark')) {
        final offset = ((image.height - 2) * image.width + 2) * 4;
        expect(raw.buffer.asUint8List().sublist(offset, offset + 3), [0, 0, 0]);
      }
      final bytes = (await image.toByteData(
        format: ui.ImageByteFormat.png,
      ))!.buffer.asUint8List();
      await Directory('build/ui-checks').create(recursive: true);
      await File('build/ui-checks/$name.png').writeAsBytes(bytes);
      image.dispose();
    });
  }

  testWidgets('a peer USB session cannot start a competing mouse engine', (
    tester,
  ) async {
    channel.current = status('EXTERNAL');
    await screen(tester, const DashboardPage());
    expect(find.text('USB already enabled'), findsOneWidget);
    expect(find.text('In use'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('jiggler-toggle')))
          .onPressed,
      isNull,
    );
    expect(channel.activations, 0);
    expect(channel.reports, isEmpty);
  });

  testWidgets('Run now is temporary and does not rewrite the saved schedule', (
    tester,
  ) async {
    final otherDay = DateTime.now().weekday == 1 ? 2 : 1;
    preferences.settings = preferences.settings.copyWith(
      scheduler: preferences.settings.scheduler.copyWith(
        windows: [
          TimeWindow(
            id: 'saved',
            days: [otherDay],
            startMinutes: 540,
            endMinutes: 1020,
          ),
        ],
      ),
    );
    channel.current = status('ACTIVE');
    await screen(tester, const DashboardPage());
    expect(find.text('Paused'), findsOneWidget);
    await tester.tap(find.text('Run now'));
    await tester.pump();
    expect(find.text('Running now'), findsOneWidget);
    expect(find.text('Use schedule'), findsOneWidget);
    expect(preferences.settings.scheduler.windows.single.id, 'saved');
    await tester.tap(find.text('Use schedule'));
    await tester.pump();
    expect(find.text('Paused'), findsOneWidget);
    await tester.tap(find.text('Run now'));
    await tester.pump();
    channel.emit(status('IDLE'));
    await tester.pump();
    channel.emit(status('ACTIVE'));
    await tester.pump();
    expect(find.text('Paused'), findsOneWidget);
  });

  for (final scenario in [
    ('phone-dark', const Size(375, 812), 1.0, true),
    ('phone-light', const Size(375, 812), 1.0, false),
    ('small-dark', const Size(320, 740), 2.2, true),
    ('landscape-dark', const Size(844, 390), 1.0, true),
  ]) {
    testWidgets('dashboard and settings fit ${scenario.$1}', (tester) async {
      await screen(
        tester,
        const DashboardPage(),
        size: scenario.$2,
        scale: scenario.$3,
        dark: scenario.$4,
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Start'), findsOneWidget);
      await capture(tester, 'dashboard-${scenario.$1}');
      await screen(
        tester,
        const SettingsPage(),
        size: scenario.$2,
        scale: scenario.$3,
        dark: scenario.$4,
      );
      expect(tester.takeException(), isNull);
      expect(find.text('System colors'), findsOneWidget);
      expect(find.textContaining('OLED'), findsNothing);
      await capture(tester, 'settings-${scenario.$1}');
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  for (final sessionState in ['ACTIVE', 'ACTIVATING', 'ERROR']) {
    testWidgets('large-text $sessionState session controls do not overflow', (
      tester,
    ) async {
      channel.current = status(sessionState);
      await screen(
        tester,
        const DashboardPage(),
        size: const Size(320, 740),
        scale: 3.2,
      );
      expect(tester.takeException(), isNull);
      await capture(tester, 'session-$sessionState-dark');
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets(
    'start is single-flight and Stop remains usable if capabilities disappear',
    (tester) async {
      final gate = Completer<void>();
      channel.activationGate = gate.future;
      await screen(tester, const DashboardPage());
      await tester.tap(find.text('Start'));
      await tester.pump();
      expect(channel.activations, 1);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const ValueKey('jiggler-toggle')))
            .onPressed,
        isNull,
      );
      gate.complete();
      await tester.pump();
      await tester.pump();
      channel.emit(status('ACTIVE', root: false));
      await tester.pump();
      expect(find.text('Stop'), findsOneWidget);
      await tester.tap(find.text('Stop'));
      await tester.pump();
      await tester.pump();
      expect(channel.stops, 1);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'tuning persists once per completed gesture and preserves every field',
    (tester) async {
      final saved = <JiggleConfig>[];
      await screen(
        tester,
        Scaffold(
          body: MovementControls(
            config: JiggleConfig.defaults(),
            onSave: (cfg) async => saved.add(cfg),
          ),
        ),
      );
      final slider = tester.widget<Slider>(
        find.byKey(const ValueKey('Distance')),
      );
      slider.onChanged!(1270);
      await tester.pump();
      expect(saved, isEmpty);
      slider.onChangeEnd!(1270);
      await tester.pump();
      expect(saved.single.amplitudePx, 1270);
      expect(saved.single.intervalMs, 80);
      expect(saved.single.humanLike, JiggleConfig.defaults().humanLike);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'orientation offers only shape-preserving choices for legacy settings',
    (tester) async {
      final saved = <JiggleConfig>[];
      await screen(
        tester,
        Scaffold(
          body: MovementControls(
            config: JiggleConfig.defaults().copyWith(
              patternId: 'figure8',
              direction: MovementDirection.up,
            ),
            onSave: (config) async => saved.add(config),
          ),
        ),
      );
      final field = tester.widget<DropdownButton<MovementDirection>>(
        find.byType(DropdownButton<MovementDirection>),
      );
      expect(find.text('Orientation'), findsOneWidget);
      expect(find.text('Direction'), findsNothing);
      expect(field.value, MovementDirection.vertical);
      expect(field.items!.map((item) => item.value), [
        MovementDirection.horizontal,
        MovementDirection.vertical,
      ]);
      field.onChanged!(MovementDirection.horizontal);
      await tester.pump();
      expect(saved.single.patternId, 'figure8');
      expect(saved.single.direction, MovementDirection.horizontal);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('failed orientation save keeps the selected orientation honest', (
    tester,
  ) async {
    await screen(
      tester,
      Scaffold(
        body: MovementControls(
          config: JiggleConfig.defaults(),
          onSave: (_) async => throw StateError('disk full'),
        ),
      ),
    );
    tester
        .widget<DropdownButton<MovementDirection>>(
          find.byType(DropdownButton<MovementDirection>),
        )
        .onChanged!(MovementDirection.vertical);
    await tester.pump();
    await tester.pump();
    expect(
      tester
          .widget<DropdownButton<MovementDirection>>(
            find.byType(DropdownButton<MovementDirection>),
          )
          .value,
      MovementDirection.horizontal,
    );
    expect(find.textContaining('disk full'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('browsing tuning does not silently replace the active pattern', (
    tester,
  ) async {
    preferences.settings = preferences.settings.copyWith(
      jiggle: preferences.settings.jiggle.copyWith(
        direction: MovementDirection.left,
      ),
    );
    await screen(tester, const PatternDetailPage(patternId: 'figure8'));
    expect(preferences.settings.jiggle.patternId, 'micro');
    await tester.tap(find.text('Use pattern'));
    await tester.pump();
    await tester.pump();
    expect(preferences.settings.jiggle.patternId, 'figure8');
    expect(preferences.settings.jiggle.direction, MovementDirection.left);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'selecting the already-active mode does not reset custom tuning',
    (tester) async {
      preferences.settings = preferences.settings.copyWith(
        jiggle: preferences.settings.jiggle.copyWith(amplitudePx: 321),
      );
      await screen(tester, const ModesListPage());
      await tester.tap(find.text('Micro-wiggle'));
      await tester.pump();
      expect(preferences.settings.jiggle.amplitudePx, 321);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'manual click failure still releases buttons and fits large text',
    (tester) async {
      channel.current = status('ACTIVE');
      channel.failure = StateError('Host detached');
      await screen(
        tester,
        const TestModePage(),
        size: const Size(320, 740),
        scale: 2.2,
      );
      await tester.scrollUntilVisible(find.text('Left Click'), 250);
      await tester.ensureVisible(find.text('Left Click'));
      await tester.pump(const Duration(milliseconds: 250));
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Left Click'));
      await tester.pump();
      await tester.pump();
      expect(channel.reports.map((r) => r.buttons), [1, 0]);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('all five previews render the paced movement plans', (
    tester,
  ) async {
    for (final pattern in PatternCatalog.patterns) {
      await screen(
        tester,
        Scaffold(
          appBar: AppBar(title: Text(pattern.name)),
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: MovementPreview(
              config: pattern.defaults.copyWith(amplitudePx: 120),
              height: 320,
            ),
          ),
        ),
      );
      for (var frame = 0; frame < 540; frame++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(tester.takeException(), isNull);
      await capture(tester, 'natural-${pattern.id}-dark');
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  test(
    'dark palettes stay black with dynamic colors and light mode stays light',
    () {
      final dynamic = ColorScheme.fromSeed(
        seedColor: Colors.green,
        brightness: Brightness.dark,
      );
      for (final theme in [
        AppTheme.dark(),
        AppTheme.dark(dynamicScheme: dynamic),
      ]) {
        expect(theme.scaffoldBackgroundColor, Colors.black);
        expect(theme.colorScheme.surface, Colors.black);
        expect(theme.canvasColor, Colors.black);
        expect(theme.navigationBarTheme.backgroundColor, Colors.black);
      }
      expect(
        AppTheme.dark(dynamicScheme: dynamic).colorScheme.primary,
        dynamic.primary,
      );
      expect(AppTheme.light().brightness, Brightness.light);
    },
  );
}
