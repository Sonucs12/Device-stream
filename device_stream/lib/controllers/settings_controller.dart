import 'package:flutter/foundation.dart';

import '../models/app_settings.dart';
import '../services/device_name.dart';
import '../services/settings_store.dart';

class SettingsController extends ChangeNotifier {
  final _store = SettingsStore();

  AppSettings value = AppSettings(deviceName: deviceName());

  Future<void> load() async {
    value = await _store.load(value);
    notifyListeners();
  }

  Future<void> update(AppSettings settings) async {
    value = settings;
    notifyListeners();
    try {
      await _store.save(settings);
    } catch (_) {
      // The setting still applies until the app closes.
    }
  }
}
