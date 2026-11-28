import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../state/app_settings_controller.dart';
import 'movement_controls.dart';
import 'movement_preview.dart';
import 'pattern_catalog.dart';

class PatternDetailPage extends ConsumerWidget {
  final String patternId;
  const PatternDetailPage({super.key, required this.patternId});
  Future<void> _apply(BuildContext context, WidgetRef ref) async {
    try {
      await ref
          .read(appSettingsControllerProvider.notifier)
          .updateJiggle(PatternCatalog.defaultsFor(patternId));
    } catch (error) {
      if (context.mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not save: $error')));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsControllerProvider);
    final saved = settings.asData?.value.jiggle;
    final definition = PatternCatalog.byId(patternId);
    final config = saved?.patternId == definition.id
        ? saved!
        : definition.defaults.copyWith(direction: saved?.direction);
    return Scaffold(
      appBar: AppBar(
        title: Text(definition.name),
        actions: [
          IconButton(
            tooltip: 'Reset to defaults',
            icon: const Icon(Icons.restart_alt),
            onPressed: saved == null ? null : () => _apply(context, ref),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            MovementPreview(config: config, height: 180),
            const SizedBox(height: 16),
            if (saved == null) ...[
              if (settings.hasError)
                Text('${settings.error}')
              else
                const Center(child: CircularProgressIndicator()),
            ] else ...[
              if (saved.patternId != definition.id)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: FilledButton.icon(
                    icon: const Icon(Icons.check),
                    label: const Text('Use pattern'),
                    onPressed: () async {
                      try {
                        await ref
                            .read(appSettingsControllerProvider.notifier)
                            .updateJiggle(config);
                      } catch (error) {
                        if (context.mounted)
                          ScaffoldMessenger.of(
                            context,
                          ).showSnackBar(SnackBar(content: Text('$error')));
                      }
                    },
                  ),
                ),
              MovementControls(
                config: config,
                onSave: ref
                    .read(appSettingsControllerProvider.notifier)
                    .updateJiggle,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
