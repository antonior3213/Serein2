import 'package:flutter/services.dart';

/// Native GTK/AppKit dialogs and Android's document picker keep file
/// selection on-device without a third-party file-picker dependency.
class FileDialogs {
  static const MethodChannel _channel = MethodChannel('serein/file_dialogs');

  static Future<String?> openVault() =>
      _channel.invokeMethod<String>('openVault');

  static Future<bool> prepareVault(String path) async =>
      await _channel.invokeMethod<bool>('prepareVault', {'path': path}) ?? false;

  static Future<void> rememberOpened(String path) async {
    try {
      await _channel.invokeMethod<void>('rememberOpened', {'path': path});
    } on PlatformException {
      // The vault is open even if the shortcut for the next request fails.
    }
  }

  static Future<bool> saveRecoveryCopy(String path) async =>
      await _channel.invokeMethod<bool>('saveRecoveryCopy', {'path': path}) ?? false;

  static Future<String?> saveVault() => _channel.invokeMethod<String>(
        'saveVault',
        const {'suggestedName': 'mi-boveda.kdbx'},
      );

  static Future<void> commitVaultFile(String path) async {
    await _channel.invokeMethod<void>(
      'commitVaultFile',
      {'path': path},
    );
  }

  static Future<bool> externalVaultMatches(String path, String digest) async =>
      await _channel.invokeMethod<bool>(
        'externalVaultMatches',
        {'path': path, 'digest': digest},
      ) ??
      false;
}
