import 'package:flutter/foundation.dart';

import '../models/app_settings.dart';
import '../services/device_name.dart';
import '../services/settings_store.dart';

class SettingsController extends ChangeNotifier {
  final _store = SettingsStore();

  AppSettings value = AppSettings(deviceName: deviceName());
  Future<void> _writes = Future.value();

  Future<void> load() async {
    value = await _store.load(value);
    notifyListeners();
  }

  Future<void> update(AppSettings settings) async {
    value = settings;
    notifyListeners();
    try {
      final write = _writes.then((_) => _store.save(settings));
      _writes = write.catchError((Object _) {});
      await write;
    } catch (_) {
      // The setting still applies until the app closes.
    }
  }
}
