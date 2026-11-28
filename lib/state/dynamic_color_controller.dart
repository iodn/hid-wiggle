import 'dart:io' show Platform;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _kDynamicColorsKey = 'use_dynamic_colors_v1';

final dynamicColorsControllerProvider =
    NotifierProvider<DynamicColorsController, bool>(
      DynamicColorsController.new,
    );

class DynamicColorsController extends Notifier<bool> {
  late Future<void> _ready;
  @override
  bool build() {
    _ready = _load();
    return Platform
        .isAndroid; // default enable on Android (Android 12+ will apply)
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getBool(_kDynamicColorsKey);
    if (raw != null && ref.mounted) state = raw;
  }

  Future<void> setEnabled(bool v) async {
    await _ready;
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setBool(_kDynamicColorsKey, v))
      throw StateError('Could not save appearance.');
    if (ref.mounted) state = v;
  }
}
