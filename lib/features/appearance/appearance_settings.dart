import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';

enum AppearanceStyle {
  standard('Predeterminado'),
  retro('Retro · Pixel Art'),
  soft('Neumorphism · Soft UI');

  const AppearanceStyle(this.label);
  final String label;
}

class AppearanceSettings {
  const AppearanceSettings({
    this.style = AppearanceStyle.standard,
    this.mode = ThemeMode.system,
    this.seed = defaultSeed,
  });

  static const defaultSeed = Colors.pink;
  final AppearanceStyle style;
  final ThemeMode mode;
  final Color seed;

  AppearanceSettings copyWith({
    AppearanceStyle? style,
    ThemeMode? mode,
    Color? seed,
  }) => AppearanceSettings(
    style: style ?? this.style,
    mode: mode ?? this.mode,
    seed: seed ?? this.seed,
  );

  static AppearanceSettings decode(String? stored) {
    if (stored == null) return const AppearanceSettings();
    try {
      final data = jsonDecode(stored);
      if (data case {
        'style': String style,
        'mode': String mode,
        'seed': int seed,
      }) {
        if (seed >= 0xff000000 && seed <= 0xffffffff) {
          return AppearanceSettings(
            style: AppearanceStyle.values.byName(style),
            mode: ThemeMode.values.byName(mode),
            seed: Color(seed),
          );
        }
      }
    } on FormatException {
      return const AppearanceSettings();
    } on ArgumentError {
      return const AppearanceSettings();
    }
    return const AppearanceSettings();
  }

  String encode() => jsonEncode({
    'style': style.name,
    'mode': mode.name,
    'seed': seed.toARGB32(),
  });
}

class AppearanceController extends ChangeNotifier {
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(resetOnError: false),
  );
  static const _key = 'onlytwo.appearance';
  AppearanceSettings _settings = const AppearanceSettings();
  AppearanceSettings get settings => _settings;
  bool _disposed = false;
  late final Future<void> _loaded = _load();

  Future<void> get ready => _loaded;

  Future<void> _load() async {
    try {
      final saved = AppearanceSettings.decode(await _storage.read(key: _key));
      if (_disposed) return;
      _settings = saved;
      notifyListeners();
    } catch (_) {
      // The default remains available if storage cannot be read.
    }
  }

  Future<void> save(AppearanceSettings settings) async {
    await ready;
    await _storage.write(key: _key, value: settings.encode());
    if (_disposed) return;
    _settings = settings;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
