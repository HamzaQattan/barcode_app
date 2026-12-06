import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ThemeController extends ChangeNotifier {
  static const _modeKey = 'app_theme_mode';

  ThemeMode _mode = ThemeMode.system;
  ThemeMode get mode => _mode;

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

  Future<void> _saveMode(ThemeMode mode) async {
    if (_disposed || mode == _mode) return;
    final preferences = await SharedPreferences.getInstance();
    final saved = await preferences.setString(_modeKey, mode.name);
    if (!saved) throw StateError('Could not save theme preference');
    _mode = mode;
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
