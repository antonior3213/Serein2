import 'package:flutter/services.dart';

class AutofillRequest {
  const AutofillRequest({
    required this.targetPackage,
    required this.targetDomain,
    required this.hasUsernameField,
    required this.hasPasswordField,
    this.lastVaultPath,
  });

  final String targetPackage;
  final String targetDomain;
  final bool hasUsernameField;
  final bool hasPasswordField;
  final String? lastVaultPath;

  factory AutofillRequest.fromMap(Map<Object?, Object?> map) => AutofillRequest(
        targetPackage: map['targetPackage'] as String? ?? '',
        targetDomain: map['targetDomain'] as String? ?? '',
        hasUsernameField: map['hasUsernameField'] as bool? ?? false,
        hasPasswordField: map['hasPasswordField'] as bool? ?? false,
        lastVaultPath: map['lastVaultPath'] as String?,
      );
}

class AutofillBridge {
  AutofillBridge._();

  static const MethodChannel _channel = MethodChannel('serein/autofill');

  static Future<AutofillRequest?> getPendingRequest() async {
    final value = await _channel.invokeMapMethod<Object?, Object?>(
      'getPendingRequest',
    );
    return value == null ? null : AutofillRequest.fromMap(value);
  }

  static Future<void> complete({
    String? username,
    String? password,
  }) =>
      _channel.invokeMethod<void>('complete', {
        'username': username,
        'password': password,
      });

  static Future<void> cancel() => _channel.invokeMethod<void>('cancel');

  static Future<Map<Object?, Object?>> getStatus() async =>
      await _channel.invokeMapMethod<Object?, Object?>('getAutofillStatus') ??
      const <Object?, Object?>{};

  static Future<bool> openSettings() async =>
      await _channel.invokeMethod<bool>('openSettings') ?? false;

  static void setRequestAvailableHandler(Future<void> Function()? handler) {
    _channel.setMethodCallHandler(handler == null ? null : (call) async {
      if (call.method == 'requestAvailable') await handler();
    });
  }
}
