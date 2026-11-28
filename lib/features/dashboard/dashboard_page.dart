import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/models/hid_gadget_profile.dart';
import '../../core/platform/gadget_channel.dart';
import '../../core/platform/gadget_providers.dart';
import '../../core/routing/app_routes.dart';
import '../../state/app_settings_controller.dart';
import '../../state/jiggler_controller.dart';
import '../../state/scheduler_enforcement_provider.dart';
import '../modes/pattern_catalog.dart';
import '../modes/movement_controls.dart';
import '../modes/movement_preview.dart';

class DashboardPage extends ConsumerStatefulWidget {
  const DashboardPage({super.key});
  @override
  ConsumerState<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends ConsumerState<DashboardPage> {
  bool _busy = false;
  String? _error;
  Future<void> _toggle(bool stop) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final channel = ref.read(gadgetChannelProvider);
      if (stop) {
        await channel.deactivate();
      } else {
        final settings = await ref.read(appSettingsControllerProvider.future);
        final usb = settings.usbIdentity;
        await channel.activateProfile(
          HidGadgetProfile.mouseBaseline(
            vendorId: usb.vendorId,
            productId: usb.productId,
            manufacturer: usb.manufacturer,
            product: usb.product,
            serialNumber: usb.serialNumber,
            maxPowerMa: usb.maxPowerMa,
          ).toMap(),
        );
      }
    } catch (error) {
      if (mounted)
        setState(
          () => _error = error is GadgetFailure ? error.message : '$error',
        );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(jigglerControllerProvider);
    final settingsAsync = ref.watch(appSettingsControllerProvider);
    final settings = settingsAsync.asData?.value;
    final statusAsync = ref.watch(gadgetStatusProvider);
    final status = statusAsync.asData?.value;
    final active = status?.state == 'ACTIVE';
    final external = status?.state == 'EXTERNAL';
    final recovery = status?.state == 'ERROR';
    final busy = _busy || status?.state == 'ACTIVATING';
    final enforcement = active ? ref.watch(schedulerEnforcementProvider) : null;
    final runNow = ref.watch(scheduleWindowOverrideProvider);
    final outputError = ref.watch(jigglerErrorProvider);
    final error =
        _error ??
        (recovery ? status?.message : null) ??
        outputError ??
        (settingsAsync.hasError ? '${settingsAsync.error}' : null) ??
        (statusAsync.hasError ? '${statusAsync.error}' : null);
    final state = busy
        ? 'Updating session'
        : recovery
        ? 'Recovery needed'
        : external
        ? 'USB already enabled'
        : active
        ? (enforcement?.shouldPause == true
              ? 'Paused'
              : outputError != null
              ? 'Retrying output'
              : runNow
              ? 'Running now'
              : 'Running')
        : status == null
        ? 'Checking USB'
        : 'Stopped';
    final ready =
        settings != null &&
        status?.rootAvailable == true &&
        status?.supportAvailable == true;
    return Scaffold(
      appBar: AppBar(
        title: const Text('HIDWiggle'),
        actions: [
          IconButton(
            tooltip: 'Testing Lab',
            icon: const Icon(Icons.science_outlined),
            onPressed: () => context.push(AppRoutes.testMode),
          ),
        ],
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                LayoutBuilder(
                  builder: (context, constraints) {
                    final heading = Row(
                      children: [
                        Icon(active ? Icons.mouse : Icons.mouse_outlined),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Semantics(
                            liveRegion: true,
                            child: Text(
                              state,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ),
                        ),
                      ],
                    );
                    final button = FilledButton.icon(
                      key: const ValueKey('jiggler-toggle'),
                      onPressed:
                          !busy && !external && (active || recovery || ready)
                          ? () => _toggle(active || recovery)
                          : null,
                      icon: busy
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Icon(
                              active || recovery
                                  ? Icons.stop
                                  : Icons.play_arrow,
                            ),
                      label: Text(
                        external
                            ? 'In use'
                            : recovery
                            ? 'Retry stop'
                            : active
                            ? 'Stop'
                            : 'Start',
                      ),
                    );
                    if (constraints.maxWidth < 330 ||
                        MediaQuery.textScalerOf(context).scale(14) > 20) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [heading, const SizedBox(height: 12), button],
                      );
                    }
                    return Row(
                      children: [
                        Expanded(child: heading),
                        const SizedBox(width: 8),
                        button,
                      ],
                    );
                  },
                ),
                if (external && status?.message != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(status!.message!),
                  ),
                if (status != null &&
                    !active &&
                    !recovery &&
                    (!status.rootAvailable || !status.supportAvailable))
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      !status.rootAvailable
                          ? 'Root access required'
                          : 'USB gadget support unavailable',
                    ),
                  ),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      error,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                if (enforcement != null && enforcement.reasons.isNotEmpty)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.schedule),
                    title: Text(enforcement.reasons.join(', ')),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.go(AppRoutes.scheduler),
                  ),
                if (active &&
                    (runNow ||
                        enforcement!.reasons.contains(
                          'Outside scheduled window',
                        )))
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: busy
                          ? null
                          : () => ref
                                .read(scheduleWindowOverrideProvider.notifier)
                                .set(!runNow),
                      icon: Icon(runNow ? Icons.schedule : Icons.play_arrow),
                      label: Text(runNow ? 'Use schedule' : 'Run now'),
                    ),
                  ),
                const SizedBox(height: 20),
                const Divider(),
                if (settings != null) ...[
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      PatternCatalog.byId(settings.jiggle.patternId).name,
                    ),
                    trailing: IconButton(
                      tooltip: 'Choose pattern',
                      icon: const Icon(Icons.tune),
                      onPressed: () => context.go(AppRoutes.modes),
                    ),
                  ),
                  MovementPreview(config: settings.jiggle, height: 140),
                  const SizedBox(height: 16),
                  MovementControls(
                    config: settings.jiggle,
                    onSave: ref
                        .read(appSettingsControllerProvider.notifier)
                        .updateJiggle,
                  ),
                  const SizedBox(height: 16),
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: const Text('USB identity'),
                    leading: const Icon(Icons.usb),
                    children: [
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          '${settings.usbIdentity.manufacturer} ${settings.usbIdentity.product}',
                        ),
                        subtitle: Text(settings.usbIdentity.vidPidLabel),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: active || busy
                            ? null
                            : () => context.push(AppRoutes.usbIdentity),
                      ),
                    ],
                  ),
                ] else if (settingsAsync.hasError)
                  TextButton.icon(
                    icon: const Icon(Icons.refresh),
                    label: const Text('Retry settings'),
                    onPressed: () =>
                        ref.invalidate(appSettingsControllerProvider),
                  )
                else
                  const Center(child: CircularProgressIndicator()),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
