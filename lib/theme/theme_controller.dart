import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_theme_pack.dart';

class ThemeController extends ChangeNotifier {
  static const _modeKey = 'app_theme_mode';
  static const _packKey = 'app_theme_pack';

  ThemeMode _mode = ThemeMode.system;
  ThemeMode get mode => _mode;

  AppThemePack _pack = AppThemePack.studio;
  AppThemePack get pack => _pack;

  bool _disposed = false;
  Future<void> _writes = Future.value();

  Future<void> restore() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final storedMode = preferences.getString(_modeKey);
      _mode = switch (storedMode) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };
      _pack = AppThemePack.fromId(preferences.getString(_packKey));
      if (!_disposed) notifyListeners();
    } catch (error) {
      debugPrint('Could not restore theme preference: ${error.runtimeType}');
    }
  }

  Future<void> setMode(ThemeMode mode) {
    final next = _writes.then((_) => _saveMode(mode));
    _writes = next.then<void>(
      (_) {},
      onError: (Object error, StackTrace stackTrace) {},
    );
    return next;
  }

  Future<void> setPack(AppThemePack pack) {
    final next = _writes.then((_) => _savePack(pack));
    _writes = next.then<void>(
      (_) {},
      onError: (Object error, StackTrace stackTrace) {},
    );
    return next;
  }

  Future<void> _saveMode(ThemeMode mode) async {
    if (_disposed || mode == _mode) return;
    final preferences = await SharedPreferences.getInstance();
    final saved = await preferences.setString(_modeKey, mode.name);
    if (!saved) throw StateError('Could not save theme preference');
    _mode = mode;
    if (!_disposed) notifyListeners();
  }

  Future<void> _savePack(AppThemePack pack) async {
    if (_disposed || pack == _pack) return;
    final preferences = await SharedPreferences.getInstance();
    final saved = await preferences.setString(_packKey, pack.id);
    if (!saved) throw StateError('Could not save theme pack preference');
    _pack = pack;
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
