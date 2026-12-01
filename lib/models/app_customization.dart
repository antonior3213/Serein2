import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

enum AppThemeMode { system, light, dark }

enum ButtonShape { soft, rounded, square }

class AppCustomization {
  const AppCustomization({
    this.themeMode = AppThemeMode.system,
    this.seedColor = 0xFF6D6870,
    this.fontFamily = 'sans-serif',
    this.buttonShape = ButtonShape.rounded,
    this.savedThemes = const {},
  });

  static const defaults = AppCustomization();

  final AppThemeMode themeMode;
  final int seedColor;
  final String fontFamily;
  final ButtonShape buttonShape;
  final Map<String, AppCustomization> savedThemes;

  double get buttonRadius => switch (buttonShape) {
        ButtonShape.soft => 8,
        ButtonShape.rounded => 16,
        ButtonShape.square => 3,
      };

  AppCustomization copyWith({
    AppThemeMode? themeMode,
    int? seedColor,
    String? fontFamily,
    ButtonShape? buttonShape,
    Map<String, AppCustomization>? savedThemes,
  }) =>
      AppCustomization(
        themeMode: themeMode ?? this.themeMode,
        seedColor: seedColor ?? this.seedColor,
        fontFamily: fontFamily ?? this.fontFamily,
        buttonShape: buttonShape ?? this.buttonShape,
        savedThemes: savedThemes ?? this.savedThemes,
      );

  Map<String, Object> toJson({bool includeSaved = true}) => {
        'themeMode': themeMode.name,
        'seedColor': seedColor,
        'fontFamily': fontFamily,
        'buttonShape': buttonShape.name,
        if (includeSaved) 'savedThemes': {
          for (final entry in savedThemes.entries)
            entry.key: entry.value.toJson(includeSaved: false),
        },
      };

  factory AppCustomization.fromJson(Object? value) {
    if (value is! Map<String, Object?>) return defaults;
    return AppCustomization(
      themeMode: AppThemeMode.values.firstWhere(
        (mode) => mode.name == value['themeMode'],
        orElse: () => defaults.themeMode,
      ),
      seedColor: value['seedColor'] is int
          ? value['seedColor']! as int
          : defaults.seedColor,
      fontFamily: const {'sans-serif', 'serif', 'monospace'}
              .contains(value['fontFamily'])
          ? value['fontFamily']! as String
          : defaults.fontFamily,
      buttonShape: ButtonShape.values.firstWhere(
        (shape) => shape.name == value['buttonShape'],
        orElse: () => defaults.buttonShape,
      ),
      savedThemes: value['savedThemes'] is Map
          ? {
              for (final entry in (value['savedThemes'] as Map).entries)
                if (entry.key is String && entry.value is Map)
                  entry.key as String: AppCustomization.fromJson(
                    Map<String, Object?>.from(entry.value as Map)
                      ..remove('savedThemes'),
                  ),
            }
          : const {},
    );
  }
}

class AppCustomizationStore {
  AppCustomizationStore._();

  static const _channel = MethodChannel('serein/preferences');
  static const _fileName = 'customization.json';
  static Future<void> _pendingSave = Future.value();

  static Future<AppCustomization> load() async {
    try {
      final encoded = Platform.isAndroid
          ? await _channel.invokeMethod<String>('loadCustomization')
          : await _settingsFile().readAsString();
      if (encoded == null || encoded.isEmpty) return AppCustomization.defaults;
      return AppCustomization.fromJson(jsonDecode(encoded));
    } on Object {
      return AppCustomization.defaults;
    }
  }

  static Future<void> save(AppCustomization settings) {
    final result = _pendingSave.then((_) => _save(settings));
    _pendingSave = result.catchError((Object _) {});
    return result;
  }

  static Future<void> _save(AppCustomization settings) async {
    final encoded = jsonEncode(settings.toJson());
    if (Platform.isAndroid) {
      final saved =
          await _channel.invokeMethod<bool>('saveCustomization', encoded);
      if (saved != true) {
        throw StateError('No se pudieron guardar los ajustes.');
      }
    } else if (Platform.isLinux || Platform.isMacOS) {
      await _saveFile(encoded);
    }
  }

  static Future<void> _saveFile(String encoded) async {
    final file = _settingsFile();
    await file.parent.create(recursive: true);
    final temporary = File('${file.path}.$pid.tmp');
    await temporary.writeAsString(encoded, flush: true);
    await temporary.rename(file.path);
  }

  static File _settingsFile() {
    final environment = Platform.environment;
    final configHome = environment['XDG_CONFIG_HOME'];
    final home = environment['HOME'] ?? Directory.current.path;
    if (Platform.isMacOS) return File('$home/Library/Application Support/Serein/$_fileName');
    final base =
        configHome == null || configHome.isEmpty ? '$home/.config' : configHome;
    return File('$base/serein/$_fileName');
  }
}
