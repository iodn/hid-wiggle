import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/routing/app_routes.dart';
import '../../core/widgets/choice_field.dart';
import '../../state/app_settings_controller.dart';
import '../../state/dynamic_color_controller.dart';
import 'widgets/donation_sheet.dart';

class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});
  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  bool _saving = false;
  Future<void> _save(Future<void> Function() action) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await action();
    } catch (error) {
      if (mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$error')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _donate() {
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => FractionallySizedBox(
        heightFactor: 0.9,
        child: DonationSheet(
          repoUrl: 'https://github.com/iodn/hid-wiggle',
          btcAddress: 'bc1qtf79uecssueu4u4u86zct46vcs0vcd2cnmvw6f',
          ethAddress: '0xCaCc52Cd2D534D869a5C61dD3cAac57455f3c2fD',
          liberapayUrl: 'https://liberapay.com/KaijinLab/donate',
          onCopy: (text, message) async {
            await Clipboard.setData(ClipboardData(text: text));
            if (context.mounted)
              ScaffoldMessenger.of(
                context,
              ).showSnackBar(SnackBar(content: Text(message)));
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(appSettingsControllerProvider);
    final data = settings.asData?.value;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            if (data == null) ...[
              if (settings.hasError)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text('${settings.error}'),
                )
              else
                const LinearProgressIndicator(),
            ] else
              Padding(
                padding: const EdgeInsets.all(16),
                child: ChoiceField<ThemeMode>(
                  label: 'Appearance',
                  value: data.themeMode,
                  items: const [
                    DropdownMenuItem(
                      value: ThemeMode.system,
                      child: Text('System'),
                    ),
                    DropdownMenuItem(
                      value: ThemeMode.light,
                      child: Text('Light'),
                    ),
                    DropdownMenuItem(
                      value: ThemeMode.dark,
                      child: Text('Dark'),
                    ),
                  ],
                  onChanged: _saving
                      ? null
                      : (mode) {
                          if (mode != null)
                            _save(
                              () => ref
                                  .read(appSettingsControllerProvider.notifier)
                                  .updateThemeMode(mode),
                            );
                        },
                ),
              ),
            SwitchListTile(
              secondary: const Icon(Icons.palette_outlined),
              title: const Text('System colors'),
              value: ref.watch(dynamicColorsControllerProvider),
              onChanged: _saving
                  ? null
                  : (v) => _save(
                      () => ref
                          .read(dynamicColorsControllerProvider.notifier)
                          .setEnabled(v),
                    ),
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.usb),
              title: const Text('USB identity'),
              subtitle: data == null
                  ? null
                  : Text(data.usbIdentity.vidPidLabel),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push(AppRoutes.usbIdentity),
            ),
            ExpansionTile(
              leading: const Icon(Icons.bug_report_outlined),
              title: const Text('Diagnostics'),
              children: [
                ListTile(
                  title: const Text('Device diagnostics'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push(AppRoutes.diagnostics),
                ),
                ListTile(
                  title: const Text('Logs'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push(AppRoutes.logs),
                ),
              ],
            ),
            ListTile(
              leading: const Icon(Icons.system_update_outlined),
              title: const Text('App updates'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push(AppRoutes.updates),
            ),
            ListTile(
              leading: const Icon(Icons.info_outline),
              title: const Text('About HIDWiggle'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push(AppRoutes.about),
            ),
            ListTile(
              leading: const Icon(Icons.favorite_border),
              title: const Text('Support development'),
              trailing: const Icon(Icons.chevron_right),
              onTap: _donate,
            ),
          ],
        ),
      ),
    );
  }
}
