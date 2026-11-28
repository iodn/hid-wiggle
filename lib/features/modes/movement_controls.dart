import 'dart:math';
import 'package:flutter/material.dart';
import '../../core/models/jiggle_config.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/choice_field.dart';

class MovementControls extends StatefulWidget {
  final JiggleConfig config;
  final Future<void> Function(JiggleConfig) onSave;
  const MovementControls({
    super.key,
    required this.config,
    required this.onSave,
  });
  @override
  State<MovementControls> createState() => _MovementControlsState();
}

class _MovementControlsState extends State<MovementControls> {
  late JiggleConfig _draft;
  bool _editing = false;
  bool _saving = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    _draft = widget.config;
  }

  @override
  void didUpdateWidget(covariant MovementControls oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_editing && !_saving) _draft = widget.config;
  }

  Future<void> _save(JiggleConfig next) async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _editing = false;
      _error = null;
    });
    try {
      await widget.onSave(next);
    } catch (error) {
      if (mounted) setState(() => _error = 'Could not save: $error');
    } finally {
      if (mounted)
        setState(() {
          _saving = false;
          _draft = widget.config;
        });
    }
  }

  Widget _slider(
    String label,
    double value,
    double min,
    double max,
    String formatted,
    JiggleConfig Function(double) update, {
    int? divisions,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 16),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 12,
          children: [
            Text(label, style: Theme.of(context).textTheme.titleSmall),
            Text(formatted),
          ],
        ),
        Slider(
          key: ValueKey(label),
          min: min,
          max: max,
          divisions: divisions,
          value: value.clamp(min, max),
          semanticFormatterCallback: (_) => formatted,
          onChanged: _saving
              ? null
              : (v) => setState(() {
                  _editing = true;
                  _draft = update(v);
                }),
          onChangeEnd: _saving ? null : (_) => _save(_draft),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ChoiceField<MovementDirection>(
        label: 'Orientation',
        value: _draft.orientation,
        items: const [
          DropdownMenuItem(
            value: MovementDirection.horizontal,
            child: Text('Horizontal'),
          ),
          DropdownMenuItem(
            value: MovementDirection.vertical,
            child: Text('Vertical'),
          ),
        ],
        onChanged: _saving
            ? null
            : (value) {
                if (value != null) _save(_draft.copyWith(direction: value));
              },
      ),
      _slider(
        'Interval',
        log(_draft.intervalMs.clamp(80, 60000) / 80) / log(750),
        0,
        1,
        Formatters.intervalFromMs(_draft.intervalMs),
        (v) => _draft.copyWith(intervalMs: (80 * pow(750, v)).round()),
      ),
      _slider(
        'Distance',
        _draft.amplitudePx.toDouble(),
        1,
        1920,
        '${_draft.amplitudePx} counts',
        (v) => _draft.copyWith(amplitudePx: v.round()),
        divisions: 1919,
      ),
      ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: const Text('Fine tuning'),
        children: [
          _slider(
            'Jitter',
            _draft.jitter,
            0,
            1,
            Formatters.percent(_draft.jitter),
            (v) => _draft.copyWith(jitter: v),
            divisions: 20,
          ),
          _slider(
            'Randomness',
            _draft.randomness,
            0,
            1,
            Formatters.percent(_draft.randomness),
            (v) => _draft.copyWith(randomness: v),
            divisions: 20,
          ),
          _slider(
            'Human-like',
            _draft.humanLike,
            0,
            1,
            Formatters.percent(_draft.humanLike),
            (v) => _draft.copyWith(humanLike: v),
            divisions: 20,
          ),
        ],
      ),
      if (_saving) const LinearProgressIndicator(),
      if (_error != null)
        Text(
          _error!,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
    ],
  );
}
