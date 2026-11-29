import 'package:flutter/services.dart';

class VaultSecurity {
  static const MethodChannel _channel = MethodChannel('serein/security');

  static Future<bool> isBiometricAvailable() async =>
      await _channel.invokeMethod<bool>('isBiometricAvailable') ?? false;

  static Future<bool> hasBiometricUnlock() async =>
      await _channel.invokeMethod<bool>('hasBiometricUnlock') ?? false;

  static Future<void> enableBiometricUnlock({
    required String masterPassword,
    required String vaultPath,
  }) =>
      _channel.invokeMethod<void>('enableBiometricUnlock', {
        'masterPassword': masterPassword,
        'vaultPath': vaultPath,
      });

  static Future<Map<String, String>> unlockWithBiometric() async {
    final result =
        await _channel.invokeMapMethod<String, String>('unlockWithBiometric');
    if (result == null ||
        result['masterPassword'] == null ||
        result['vaultPath'] == null) {
      throw PlatformException(
        code: 'BIOMETRIC_UNLOCK_FAILED',
        message: 'No se pudo desbloquear la bóveda.',
      );
    }
    return result;
  }

  static Future<void> disableBiometricUnlock() =>
      _channel.invokeMethod<void>('disableBiometricUnlock');
}
