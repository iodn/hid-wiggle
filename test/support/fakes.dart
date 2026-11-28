import 'dart:async';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:hid_wiggle/core/models/app_settings.dart';
import 'package:hid_wiggle/core/platform/gadget_channel.dart';
import 'package:hid_wiggle/core/services/preferences_repository.dart';

GadgetStatus status(String state, {bool root = true}) => GadgetStatus(
  rootAvailable: root,
  supportAvailable: root,
  udcList: const ['fixture'],
  state: state,
  activeProfileId: state == 'ACTIVE' ? 'mouse' : null,
  message: null,
);

class FakeChannel extends GadgetChannel {
  GadgetStatus current = status('IDLE');
  final events = StreamController<GadgetStatus>.broadcast(sync: true);
  final reports = <({int dx, int dy, int wheel, int buttons})>[];
  Future<void>? mouseGate;
  Future<void>? activationGate;
  Object? failure;
  Object? stopFailure;
  int activations = 0;
  int stops = 0;
  final awakeRequests = <bool>[];
  @override
  Future<void> setMovementAwake(bool active) async {
    awakeRequests.add(active);
  }

  void emit(GadgetStatus next) {
    current = next;
    events.add(next);
  }

  @override
  Future<GadgetStatus> getStatus() async => current;
  @override
  Stream<GadgetStatus> watchStatus() async* {
    yield current;
    yield* events.stream;
  }

  @override
  Future<void> testMouseMove({
    int dx = 0,
    int dy = 0,
    int wheel = 0,
    int buttons = 0,
  }) async {
    reports.add((dx: dx, dy: dy, wheel: wheel, buttons: buttons));
    await mouseGate;
    if (failure != null) throw failure!;
  }

  @override
  Future<void> activateProfile(Map<String, dynamic> profile) async {
    activations++;
    await activationGate;
    emit(status('ACTIVE'));
  }

  @override
  Future<void> deactivate() async {
    stops++;
    if (stopFailure != null) throw stopFailure!;
    emit(status('IDLE'));
  }
}

class MemoryPreferences extends PreferencesRepository {
  AppSettings settings;
  bool fail = false;
  Future<void>? saveGate;
  MemoryPreferences(SharedPreferences prefs, this.settings) : super(prefs);
  @override
  Future<AppSettings?> loadSettings() async => settings;
  @override
  Future<void> saveSettings(AppSettings next) async {
    await saveGate;
    if (fail) throw StateError('disk full');
    settings = next;
  }
}
