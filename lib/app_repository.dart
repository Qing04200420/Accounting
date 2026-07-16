import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';

class AppRepository {
  AppRepository({SharedPreferences? preferences}) : _preferences = preferences;

  static const _storageKey = 'expense_tracker_v1_data';
  SharedPreferences? _preferences;

  Future<SharedPreferences> get _prefs async =>
      _preferences ??= await SharedPreferences.getInstance();

  Future<AppData> load() async {
    final raw = (await _prefs).getString(_storageKey);
    if (raw == null || raw.isEmpty) return AppData();
    try {
      return AppData.decode(raw);
    } on Object {
      return AppData();
    }
  }

  Future<void> save(AppData data) async {
    await (await _prefs).setString(_storageKey, data.encode());
  }

  Future<void> clear() async {
    await (await _prefs).remove(_storageKey);
  }
}
