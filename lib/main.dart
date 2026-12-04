import 'dart:async';
import 'dart:io';
import 'dart:ui' show ImageFilter;

import 'package:flutter/gestures.dart' show PointerSignalEvent;
import 'package:flutter/services.dart' show HardwareKeyboard, KeyEvent, HapticFeedback;
import 'package:material_ui/material_ui.dart';
import 'package:tom_kpasslib/tom_kpasslib.dart';

import 'models/app_customization.dart';
import 'services/autofill_bridge.dart';
import 'services/clipboard_guard.dart';
import 'services/file_dialogs.dart';
import 'services/native_messaging.dart';
import 'services/password_generator.dart';
import 'services/vault_repository.dart';
import 'services/vault_security.dart';

Future<void> main(List<String> args) async {
  final nativeMessagingSession =
      await NativeMessagingSession.fromArguments(args);
  runApp(SereinApp(nativeMessagingSession: nativeMessagingSession));
}

class SereinApp extends StatefulWidget {
  const SereinApp({this.nativeMessagingSession, super.key});

  final NativeMessagingSession? nativeMessagingSession;

  @override
  State<SereinApp> createState() => _SereinAppState();
}

class _SereinAppState extends State<SereinApp> {
  final _dialogs = _DialogObserver();
  ThemeMode _themeMode = ThemeMode.system;
  AppCustomization _customization = AppCustomization.defaults;

  @override
  void initState() {
    super.initState();
    unawaited(_loadCustomization());
  }

  Future<void> _loadCustomization() async {
    final saved = await AppCustomizationStore.load();
    if (!mounted) return;
    setState(() {
      _customization = saved;
      _themeMode = _themeModeFrom(saved.themeMode);
    });
  }

  ThemeMode _themeModeFrom(AppThemeMode mode) => switch (mode) {
        AppThemeMode.system => ThemeMode.system,
        AppThemeMode.light => ThemeMode.light,
        AppThemeMode.dark => ThemeMode.dark,
      };

  void _updateCustomization(AppCustomization settings) {
    setState(() {
      _customization = settings;
      _themeMode = _themeModeFrom(settings.themeMode);
    });
    _persistCustomization(settings);
  }

  void _persistCustomization(AppCustomization settings) {
    unawaited(AppCustomizationStore.save(settings).catchError((_) {}));
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Serein',
      debugShowCheckedModeBanner: false,
      navigatorObservers: [_dialogs],
      themeMode: _themeMode,
      theme: _buildTheme(Brightness.light),
      darkTheme: _buildTheme(Brightness.dark),
      builder: (context, child) {
        final dark = Theme.of(context).brightness == Brightness.dark;
        final accent = Color(_customization.seedColor);
        final base = dark ? const Color(0xFF13151C) : const Color(0xFFF9F8FA);
        return Stack(
          fit: StackFit.expand,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color.lerp(base, accent, dark ? 0.32 : 0.23)!,
                    Color.lerp(base, accent, dark ? 0.13 : 0.08)!,
                    Color.lerp(base, accent, dark ? 0.26 : 0.18)!,
                  ],
                ),
              ),
            ),
            Positioned(
              top: -160,
              right: -120,
              child: _GlassGlow(color: accent),
            ),
            Positioned(
              bottom: -180,
              left: -140,
              child: _GlassGlow(color: Color.lerp(accent, Colors.white, 0.45)!),
            ),
            if (child != null) child,
          ],
        );
      },
      home: VaultGate(
        dismissDialogs: _dialogs.dismissAll,
        nativeMessagingSession: widget.nativeMessagingSession,
        onToggleTheme: () => setState(() {
          final dark = _themeMode == ThemeMode.dark || _themeMode == ThemeMode.system &&
              WidgetsBinding.instance.platformDispatcher.platformBrightness == Brightness.dark;
          final mode = dark
              ? AppThemeMode.light
              : AppThemeMode.dark;
          _customization = _customization.copyWith(themeMode: mode);
          _themeMode = _themeModeFrom(mode);
          _persistCustomization(_customization);
        }),
        themeMode: _themeMode,
        onCustomize: (context) => showDialog<void>(
          context: context,
          builder: (_) => _CustomizationDialog(
            settings: _customization,
            onChanged: _updateCustomization,
          ),
        ),
      ),
    );
  }

  ThemeData _buildTheme(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final radius = _customization.buttonRadius;
    final family = _customization.fontFamily;
    final scheme = ColorScheme.fromSeed(
      seedColor: Color(_customization.seedColor),
      brightness: brightness,
      surface: Color.lerp(
        dark ? const Color(0xFF202127) : Colors.white,
        Color(_customization.seedColor),
        dark ? 0.16 : 0.08,
      ),
    );
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: Colors.transparent,
      fontFamily: family,
      textTheme: ThemeData(brightness: brightness).textTheme.copyWith(
            displaySmall: const TextStyle(
              fontWeight: FontWeight.w700,
              letterSpacing: -1.2,
              height: 1.05,
            ).copyWith(fontFamily: family),
            headlineMedium: const TextStyle(
              fontWeight: FontWeight.w700,
              letterSpacing: -0.6,
            ).copyWith(fontFamily: family),
            titleLarge: const TextStyle(
              fontWeight: FontWeight.w600,
            ).copyWith(fontFamily: family),
          ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerHighest.withValues(alpha: dark ? 0.68 : 0.78),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radius),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radius),
          borderSide: BorderSide(
            color: dark ? Colors.white12 : const Color(0xFFE9E7E0),
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radius),
          borderSide: BorderSide(color: scheme.primary, width: 1.4),
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      ),
      cardTheme: CardThemeData(
        color: scheme.surfaceContainerHigh.withValues(alpha: dark ? 0.74 : 0.80),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius + 6),
          side: BorderSide(
            color: dark ? Colors.white10 : const Color(0xFFECEAE4),
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 50),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radius),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 50),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radius),
          ),
          side: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: dark ? Colors.white12 : const Color(0xFFECEAE4),
        space: 1,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        centerTitle: true,
        elevation: 0,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surfaceContainerHigh,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        shape: const CircleBorder(),
      ),
      navigationRailTheme: const NavigationRailThemeData(
        backgroundColor: Colors.transparent,
      ),
    );
  }
}

class _GlassGlow extends StatelessWidget {
  const _GlassGlow({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: Container(
          width: 440,
          height: 440,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: [color.withValues(alpha: 0.65), color.withValues(alpha: 0)],
            ),
          ),
        ),
      );
}

class _GlassPanel extends StatelessWidget {
  const _GlassPanel({required this.child, this.selected = false, this.radius = 24});

  final Widget child;
  final bool selected;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final tint = Theme.of(context).colorScheme.primary;
    final border = BorderRadius.circular(radius);
    return Container(
      decoration: BoxDecoration(
        borderRadius: border,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.18 : 0.07),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: border,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: border,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: dark
                    ? [Color.lerp(Colors.white, tint, 0.32)!.withValues(alpha: selected ? 0.32 : 0.24), tint.withValues(alpha: 0.12)]
                    : [Color.lerp(Colors.white, tint, 0.10)!.withValues(alpha: selected ? 0.82 : 0.70), Color.lerp(Colors.white, tint, 0.20)!.withValues(alpha: 0.38)],
              ),
              border: Border.all(color: Colors.white.withValues(alpha: dark ? 0.22 : 0.75)),
            ),
            child: Material(type: MaterialType.transparency, child: child),
          ),
        ),
      ),
    );
  }
}

// Removing a dialog completes its future and drops its overlay immediately.
class _DialogObserver extends NavigatorObserver {
  final _routes = <PopupRoute<dynamic>>[];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PopupRoute<dynamic>) _routes.add(route);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => _routes.remove(route);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) => _routes.remove(route);

  void dismissAll() {
    for (final route in _routes.reversed.toList()) {
      if (route.isActive) navigator?.removeRoute(route);
    }
  }
}

class VaultGate extends StatefulWidget {
  const VaultGate({
    required this.dismissDialogs,
    this.nativeMessagingSession,
    required this.onToggleTheme,
    required this.themeMode,
    required this.onCustomize,
    super.key,
  });

  final VoidCallback dismissDialogs;
  final NativeMessagingSession? nativeMessagingSession;
  final VoidCallback onToggleTheme;
  final ThemeMode themeMode;
  final Future<void> Function(BuildContext context) onCustomize;

  @override
  State<VaultGate> createState() => _VaultGateState();
}

class _VaultGateState extends State<VaultGate> with WidgetsBindingObserver {
  final VaultRepository _repository = VaultRepository();
  bool _busy = false;
  bool _biometricAvailable = false;
  bool _biometricEnabled = false;
  bool _autofillSupported = false;
  bool _autofillEnabled = false;
  int _failedAttempts = 0;
  DateTime? _lockedUntil;
  AutofillRequest? _autofillRequest;
  bool _autofillHandling = false;
  bool _autofillPickerShown = false;
  int _lockGeneration = 0;
  bool _background = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_refreshBiometricState());
    if (Platform.isAndroid) {
      unawaited(_refreshAutofillState());
      AutofillBridge.setRequestAvailableHandler(_loadAutofillRequest);
      unawaited(_loadAutofillRequest());
    }
    if (widget.nativeMessagingSession != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _showMessage(
          'Solicitud de autocompletado para ${widget.nativeMessagingSession!.request.domain}. Abre tu bóveda para continuar.',
        );
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (Platform.isAndroid) AutofillBridge.setRequestAvailableHandler(null);
    _repository.close();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden || state == AppLifecycleState.paused) {
      if (!_background) {
        _background = true;
        _closeVault();
      }
    }
    if (state == AppLifecycleState.resumed) {
      _background = false;
      if (Platform.isAndroid) unawaited(_loadAutofillRequest());
    }
  }

  Future<void> _createVault() async {
    String? path;
    try {
      path = await FileDialogs.saveVault();
    } on Object {
      if (mounted) _showMessage('No se pudo abrir el selector de archivos.');
      return;
    }
    if (path == null || !mounted) return;

    final password = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (context) => const _CreatePasswordDialog(),
    );
    if (password == null || !mounted) return;

    setState(() => _busy = true);
    try {
      await _repository.create(
        path: _withKdbxExtension(path),
        password: password,
      );
      if (mounted) {
        setState(() {});
        if (widget.nativeMessagingSession != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            unawaited(_showNativeAutofillChooser());
          });
        }
      }
    } on VaultAlreadyExistsException {
      if (mounted) _showMessage('Ya existe una bóveda con ese nombre. Elige otro archivo para crearla.');
    } on VaultExportException {
      if (mounted) {
        _showMessage(
          'Serein guardó una copia privada. Pulsa Reintentar para actualizar el documento elegido.',
        );
      }
    } on Object {
      if (mounted) _showMessage('No se pudo crear la bóveda.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openVault() async {
    String? path;
    try {
      path = await FileDialogs.openVault();
    } on Object {
      if (mounted) _showMessage('No se pudo abrir el selector de archivos.');
      return;
    }
    if (path == null || !mounted) return;

    final retryAt = _lockedUntil;
    if (retryAt != null && DateTime.now().isBefore(retryAt)) {
      _showMessage('Espera un momento antes de volver a intentarlo.');
      return;
    }

    final password = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (context) => const _OpenPasswordDialog(),
    );
    if (password == null || !mounted) return;

    setState(() => _busy = true);
    try {
      await _repository.open(path: path, password: password);
      _failedAttempts = 0;
      _lockedUntil = null;
      if (mounted) setState(() {});
      if (widget.nativeMessagingSession != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          unawaited(_showNativeAutofillChooser());
        });
      } else if (_autofillRequest != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          unawaited(_showAutofillChooser());
        });
      }
    } on Object {
      _failedAttempts += 1;
      if (_failedAttempts >= 5) {
        _lockedUntil = DateTime.now().add(const Duration(seconds: 30));
        _failedAttempts = 0;
      }
      if (mounted) {
        _showMessage(
          'No se pudo abrir la bóveda. Comprueba el archivo y la contraseña.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _refreshBiometricState() async {
    if (!Platform.isAndroid) return;
    try {
      final available = await VaultSecurity.isBiometricAvailable();
      final enabled = await VaultSecurity.hasBiometricUnlock();
      if (!mounted) return;
      setState(() {
        _biometricAvailable = available;
        _biometricEnabled = enabled;
      });
    } on Object {
      if (!mounted) return;
      setState(() {
        _biometricAvailable = false;
        _biometricEnabled = false;
      });
    }
  }

  Future<void> _loadAutofillRequest() async {
    if (!Platform.isAndroid || !mounted) return;
    try {
      final request = await AutofillBridge.getPendingRequest();
      if (!mounted || _background || request == null) return;
      setState(() => _autofillRequest = request);
      if (!_autofillHandling) {
        _autofillHandling = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          unawaited(_unlockVaultForAutofill());
        });
      }
    } on Object {
      // An ordinary app launch has no Autofill request.
    }
  }

  Future<void> _unlockVaultForAutofill() async {
    final generation = _lockGeneration;
    final request = _autofillRequest;
    if (!mounted || request == null) return;
    await _refreshBiometricState();
    if (!mounted || generation != _lockGeneration) return;
    if (_repository.isOpen) {
      await _showAutofillChooser();
      return;
    }

    final lastPath = request.lastVaultPath;
    if (lastPath == null || lastPath.isEmpty) {
      _showMessage('Abre tu bóveda para elegir una credencial de Serein.');
      _autofillHandling = false;
      return;
    }

    setState(() => _busy = true);
    var opened = false;
    if (_biometricEnabled) {
      try {
        final credential = await VaultSecurity.unlockWithBiometric();
        if (!mounted || generation != _lockGeneration) return;
        await _repository.open(
          path: credential['vaultPath']!,
          password: credential['masterPassword']!,
        );
        opened = true;
      } on Object {
        // The user can always fall back to the master password below.
      }
    }
    if (!opened && mounted && generation == _lockGeneration) {
      final password = await showDialog<String>(
        context: context,
        barrierDismissible: false,
        builder: (context) => const _OpenPasswordDialog(),
      );
      if (password != null && mounted) {
        try {
          await _repository.open(path: lastPath, password: password);
          opened = true;
        } on Object {
          _showMessage('No se pudo abrir la bóveda con esa contraseña.');
        }
      }
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (opened && _repository.isOpen && generation == _lockGeneration) {
      setState(() {});
      await _showAutofillChooser();
    } else {
      _autofillHandling = false;
    }
  }

  Future<void> _showAutofillChooser() async {
    final request = _autofillRequest;
    if (!mounted ||
        request == null ||
        !_repository.isOpen ||
        _autofillPickerShown) {
      return;
    }
    _autofillPickerShown = true;
    final matchingEntries = _repository.entries.where((entry) {
      final tags = _repository.field(entry, 'Tags');
      final packageTag = 'app:${request.targetPackage}';
      final hasPackageMatch = request.targetPackage.isNotEmpty &&
          tags
              .split(RegExp(r'[,;\s]+'))
              .any((tag) => tag.trim() == packageTag);
      final webHost = _normalizeHost(request.targetDomain);
      if (request.targetDomain.isEmpty) return hasPackageMatch;
      if (webHost.isEmpty) return false;
      final entryHost = _normalizeHost(_repository.field(entry, 'URL'));
      return entryHost == webHost;
    }).toList(growable: false);

    final otherEntries = _repository.entries
        .where((entry) => !matchingEntries.contains(entry))
        .toList(growable: false);
    final selection = await showDialog<_AutofillSelection>(
      context: context,
      barrierDismissible: false,
      builder: (context) => _AutofillPickerDialog(
        target: request.targetDomain.isNotEmpty
            ? request.targetDomain
            : request.targetPackage,
        hasPasswordField: request.hasPasswordField,
        entries: [...matchingEntries, ...otherEntries],
        matchingCount: matchingEntries.length,
        repository: _repository,
      ),
    );
    _autofillPickerShown = false;
    if (!mounted) return;
    _autofillRequest = null;
    _autofillHandling = false;
    if (selection == null || !_repository.isOpen) {
      await AutofillBridge.cancel();
      return;
    }

    final username = selection.generatedPassword || !request.hasUsernameField
        ? null
        : _repository.field(selection.entry!, 'UserName');
    final password = selection.generatedPassword
        ? PasswordGenerator.randomPassword(length: 24)
        : request.hasPasswordField ? _repository.field(selection.entry!, 'Password') : null;
    try {
      await AutofillBridge.complete(username: username, password: password);
      _autofillRequest = null;
    } on Object {
      _showMessage('No se pudo completar el formulario.');
      await AutofillBridge.cancel();
    }
  }

  Future<void> _showNativeAutofillChooser() async {
    final session = widget.nativeMessagingSession;
    if (!mounted ||
        session == null ||
        !_repository.isOpen ||
        _autofillPickerShown) {
      return;
    }
    _autofillPickerShown = true;
    final domain = _normalizeHost(session.request.domain);
    final matchingEntries = _repository.entries.where((entry) {
      return domain.isNotEmpty &&
          _normalizeHost(_repository.field(entry, 'URL')) == domain;
    }).toList(growable: false);
    final selection = await showDialog<_AutofillSelection>(
      context: context,
      barrierDismissible: false,
      builder: (context) => _AutofillPickerDialog(
        target: session.request.domain,
        hasPasswordField: session.request.hasPassword,
        entries: matchingEntries,
        repository: _repository,
      ),
    );
    _autofillPickerShown = false;
    if (!mounted) return;
    if (selection == null || !_repository.isOpen) {
      await session.cancel();
      return;
    }
    final username = selection.generatedPassword || !session.request.hasUsername
        ? null
        : _repository.field(selection.entry!, 'UserName');
    final password = selection.generatedPassword
        ? PasswordGenerator.randomPassword(length: 24)
        : session.request.hasPassword
            ? _repository.field(selection.entry!, 'Password')
            : null;
    await session.complete(username: username, password: password);
  }

  Future<void> _openAutofillSettings() async {
    if (!Platform.isAndroid) return;
    try {
      await _refreshAutofillState();
      if (!_autofillSupported) {
        _showMessage('Este teléfono no admite servicios de autocompletado.');
        return;
      }
      if (_autofillEnabled) {
        _showMessage('Serein ya está seleccionado para autocompletar.');
        return;
      }
      final enabled = await AutofillBridge.openSettings();
      await _refreshAutofillState();
      _showMessage(enabled || _autofillEnabled
          ? 'Autocompletado de Serein activado.'
          : 'Selecciona Serein en la pantalla de autocompletado de Android.');
    } on Object {
      _showMessage('No se pudieron abrir los ajustes de autocompletado.');
    }
  }

  Future<void> _refreshAutofillState() async {
    if (!Platform.isAndroid) return;
    try {
      final status = await AutofillBridge.getStatus();
      if (!mounted) return;
      setState(() {
        _autofillSupported = status['supported'] == true;
        _autofillEnabled = status['enabled'] == true;
      });
    } on Object {
      if (!mounted) return;
      setState(() {
        _autofillSupported = false;
        _autofillEnabled = false;
      });
    }
  }

  String _normalizeHost(String value) {
    final parsed = Uri.tryParse(
      value.contains('://') ? value : 'https://$value',
    );
    if (parsed == null || !(parsed.isScheme('https') || parsed.isScheme('http')) ||
        parsed.userInfo.isNotEmpty) {
      return '';
    }
    return parsed.host.toLowerCase();
  }

  Future<void> _enableBiometricUnlock() async {
    final path = _repository.path;
    if (path == null || !Platform.isAndroid) return;
    if (!_biometricAvailable) {
      _showMessage(
          'Configura una huella compatible en Android e inténtalo de nuevo.');
      return;
    }

    final password = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (context) => const _OpenPasswordDialog(),
    );
    if (password == null || !mounted) return;

    setState(() => _busy = true);
    try {
      await _repository.verifyMasterPassword(
        password,
        verifyExternalDocument: true,
      );
      await VaultSecurity.enableBiometricUnlock(
        masterPassword: password,
        vaultPath: path,
      );
      await _refreshBiometricState();
      if (mounted) _showMessage('Desbloqueo con huella activado.');
    } on Object {
      if (mounted) {
        _showMessage(
          'No se pudo activar la huella. Comprueba la contraseña y vuelve a intentarlo.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _disableBiometricUnlock() async {
    if (!Platform.isAndroid || !_biometricEnabled) return;
    final password = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (context) => const _OpenPasswordDialog(),
    );
    if (password == null || !mounted) return;

    setState(() => _busy = true);
    try {
      await _repository.verifyMasterPassword(password);
      await VaultSecurity.disableBiometricUnlock();
      await _refreshBiometricState();
      if (mounted) _showMessage('Desbloqueo con huella desactivado.');
    } on Object {
      if (mounted) {
        _showMessage(
          'No se pudo desactivar la huella. Comprueba la contraseña e inténtalo otra vez.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _unlockWithBiometric() async {
    if (!Platform.isAndroid || _busy || !_biometricEnabled) return;
    setState(() => _busy = true);
    final generation = _lockGeneration;
    try {
      final credential = await VaultSecurity.unlockWithBiometric();
      if (!mounted || generation != _lockGeneration) return;
      await _repository.open(
        path: credential['vaultPath']!,
        password: credential['masterPassword']!,
      );
      _failedAttempts = 0;
      _lockedUntil = null;
      if (mounted) setState(() {});
    } on Object {
      if (mounted) {
        _showMessage(
          'No se pudo desbloquear con huella. Abre la bóveda con la contraseña maestra.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _closeVault() {
    _lockGeneration++;
    widget.dismissDialogs();
    unawaited(ClipboardGuard.instance.clearIfCurrent());
    _repository.close();
    _autofillHandling = false;
    _busy = false;
    if (mounted) setState(() {});
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String _withKdbxExtension(String path) =>
      path.toLowerCase().endsWith('.kdbx') ? path : '$path.kdbx';

  @override
  Widget build(BuildContext context) {
    if (_autofillRequest?.lastVaultPath?.isNotEmpty == true) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.lock_outline_rounded, size: 36),
                const SizedBox(height: 12),
                Text('Contraseñas de Serein',
                    style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 8),
                const Text('Desbloquea tu bóveda para elegir una cuenta.',
                    textAlign: TextAlign.center),
                const SizedBox(height: 16),
                if (_busy)
                  const CircularProgressIndicator()
                else
                  FilledButton.tonal(
                    onPressed: () => unawaited(_unlockVaultForAutofill()),
                    child: const Text('Desbloquear'),
                  ),
                TextButton(
                  onPressed: () => unawaited(AutofillBridge.cancel()),
                  child: const Text('Cancelar'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    if (_repository.isOpen) {
      return VaultWorkspace(
        repository: _repository,
        onLock: _closeVault,
        onToggleTheme: widget.onToggleTheme,
        themeMode: widget.themeMode,
        biometricAvailable: _biometricAvailable,
        biometricEnabled: _biometricEnabled,
        onEnableBiometric: _enableBiometricUnlock,
        onDisableBiometric: _disableBiometricUnlock,
        onConfigureAutofill: _openAutofillSettings,
        autofillSupported: _autofillSupported,
        autofillEnabled: _autofillEnabled,
        onCustomize: () => widget.onCustomize(context),
      );
    }

    return _WelcomeScreen(
      busy: _busy,
      onCreate: _createVault,
      onOpen: _openVault,
      onToggleTheme: widget.onToggleTheme,
      themeMode: widget.themeMode,
      onCustomize: () => widget.onCustomize(context),
      biometricEnabled: _biometricEnabled,
      onBiometricUnlock: _unlockWithBiometric,
    );
  }
}

class _WelcomeScreen extends StatelessWidget {
  const _WelcomeScreen({
    required this.busy,
    required this.onCreate,
    required this.onOpen,
    required this.onToggleTheme,
    required this.themeMode,
    required this.onCustomize,
    required this.biometricEnabled,
    required this.onBiometricUnlock,
  });

  final bool busy;
  final VoidCallback onCreate;
  final VoidCallback onOpen;
  final VoidCallback onToggleTheme;
  final ThemeMode themeMode;
  final VoidCallback onCustomize;
  final bool biometricEnabled;
  final VoidCallback onBiometricUnlock;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Serein'),
        actions: [
          IconButton(
            tooltip: 'Personalización',
            onPressed: onCustomize,
            icon: const Icon(Icons.palette_outlined),
          ),
          IconButton(
            tooltip: 'Cambiar tema',
            onPressed: onToggleTheme,
            icon: Icon(theme.brightness == Brightness.dark
                ? Icons.light_mode_outlined : Icons.dark_mode_outlined),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: _GlassPanel(
                radius: 28,
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Align(
                        alignment: Alignment.center,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: Image.asset('assets/branding/serein_icon_256.png',
                              width: 88, height: 88, excludeFromSemantics: true),
                        ),
                      ),
                      const SizedBox(height: 24),
                      Text('Tu bóveda', textAlign: TextAlign.center, style: theme.textTheme.headlineMedium),
                      const SizedBox(height: 8),
                      Text('Abre tu archivo KeePass (.kdbx) o crea uno para guardar tus contraseñas en este dispositivo.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyLarge?.copyWith(color: scheme.onSurfaceVariant)),
                      const SizedBox(height: 24),
                      if (biometricEnabled) ...[
                        FilledButton.icon(onPressed: busy ? null : onBiometricUnlock,
                            icon: const Icon(Icons.fingerprint_rounded), label: const Text('Desbloquear con huella')),
                        const SizedBox(height: 10),
                      ],
                      FilledButton.tonalIcon(onPressed: busy ? null : onOpen,
                          icon: const Icon(Icons.folder_open_rounded), label: const Text('Abrir una bóveda')),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(onPressed: busy ? null : onCreate,
                          icon: const Icon(Icons.add_rounded), label: const Text('Crear una bóveda')),
                      if (busy) ...[
                        const SizedBox(height: 16),
                        const LinearProgressIndicator(semanticsLabel: 'Abriendo la bóveda'),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CreatePasswordDialog extends StatefulWidget {
  const _CreatePasswordDialog();

  @override
  State<_CreatePasswordDialog> createState() => _CreatePasswordDialogState();
}

class _CreatePasswordDialogState extends State<_CreatePasswordDialog> {
  final _formKey = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  bool _obscure = true;

  @override
  void dispose() {
    _password.clear();
    _confirmation.clear();
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Protege tu bóveda'),
      content: SizedBox(
        width: 390,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Elige una contraseña maestra larga que puedas recordar. No se puede recuperar si la olvidas.',
              ),
              const SizedBox(height: 20),
              TextFormField(
                controller: _password,
                autofocus: true,
                obscureText: _obscure,
                enableSuggestions: false,
                autocorrect: false,
                enableIMEPersonalizedLearning: false,
                decoration: InputDecoration(
                  labelText: 'Contraseña maestra',
                  suffixIcon: IconButton(
                    onPressed: () => setState(() => _obscure = !_obscure),
                    icon: Icon(
                      _obscure ? Icons.visibility : Icons.visibility_off,
                    ),
                  ),
                ),
                validator: (value) => (value ?? '').length < 12
                    ? 'Usa al menos 12 caracteres.'
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _confirmation,
                obscureText: _obscure,
                enableSuggestions: false,
                autocorrect: false,
                enableIMEPersonalizedLearning: false,
                decoration:
                    const InputDecoration(labelText: 'Repite la contraseña'),
                validator: (value) => value != _password.text
                    ? 'Las contraseñas no coinciden.'
                    : null,
                onFieldSubmitted: (_) => _submit(),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Crear bóveda')),
      ],
    );
  }

  void _submit() {
    if (_formKey.currentState?.validate() ?? false) {
      Navigator.pop(context, _password.text);
    }
  }
}

class _OpenPasswordDialog extends StatefulWidget {
  const _OpenPasswordDialog();

  @override
  State<_OpenPasswordDialog> createState() => _OpenPasswordDialogState();
}

class _OpenPasswordDialogState extends State<_OpenPasswordDialog> {
  final _password = TextEditingController();
  bool _obscure = true;

  @override
  void dispose() {
    _password.clear();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Abrir bóveda'),
      content: SizedBox(
        width: 370,
        child: TextField(
          controller: _password,
          autofocus: true,
          obscureText: _obscure,
          enableSuggestions: false,
          autocorrect: false,
          enableIMEPersonalizedLearning: false,
          decoration: InputDecoration(
            labelText: 'Contraseña maestra',
            suffixIcon: IconButton(
              onPressed: () => setState(() => _obscure = !_obscure),
              icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
            ),
          ),
          onSubmitted: (_) => _submit(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Desbloquear')),
      ],
    );
  }

  void _submit() {
    if (_password.text.isNotEmpty) {
      Navigator.pop(context, _password.text);
    }
  }
}

enum _VaultSection { all, favorites, trash }

class VaultWorkspace extends StatefulWidget {
  const VaultWorkspace({
    required this.repository,
    required this.onLock,
    required this.onToggleTheme,
    required this.themeMode,
    required this.biometricAvailable,
    required this.biometricEnabled,
    required this.onEnableBiometric,
    required this.onDisableBiometric,
    required this.onConfigureAutofill,
    required this.autofillSupported,
    required this.autofillEnabled,
    required this.onCustomize,
    super.key,
  });

  final VaultRepository repository;
  final VoidCallback onLock;
  final VoidCallback onToggleTheme;
  final ThemeMode themeMode;
  final bool biometricAvailable;
  final bool biometricEnabled;
  final Future<void> Function() onEnableBiometric;
  final Future<void> Function() onDisableBiometric;
  final Future<void> Function() onConfigureAutofill;
  final bool autofillSupported;
  final bool autofillEnabled;
  final VoidCallback onCustomize;

  @override
  State<VaultWorkspace> createState() => _VaultWorkspaceState();
}

class _VaultWorkspaceState extends State<VaultWorkspace> {
  final _search = TextEditingController();
  _VaultSection _section = _VaultSection.all;
  KdbxEntry? _selected;
  bool _saving = false;
  Timer? _activityTimer;
  Timer? _conflictCheckTimer;
  List<String> _conflictPaths = const [];
  bool _checkingConflicts = false;
  bool _reviewingConflicts = false;

  @override
  void initState() {
    super.initState();
    final entries = widget.repository.entries;
    WidgetsBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
    HardwareKeyboard.instance.addHandler(_onKey);
    _selected = entries.isEmpty ? null : entries.first;
    _resetActivityTimer();
    _refreshConflicts();
    _conflictCheckTimer = Timer.periodic(
      const Duration(seconds: 10),
      (_) => _refreshConflicts(),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
    HardwareKeyboard.instance.removeHandler(_onKey);
    _activityTimer?.cancel();
    _conflictCheckTimer?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _resetActivityTimer() {
    _activityTimer?.cancel();
    _activityTimer = Timer(const Duration(minutes: 5), () {
      if (mounted) widget.onLock();
    });
  }

  void _onPointer(PointerEvent event) {
    if (event is PointerDownEvent || event is PointerSignalEvent ||
        event is PointerMoveEvent && event.down) {
      _resetActivityTimer();
    }
  }

  bool _onKey(KeyEvent event) {
    _resetActivityTimer();
    return false;
  }

  Future<void> _refreshConflicts() async {
    if (_checkingConflicts) return;
    _checkingConflicts = true;
    try {
      final conflicts = await widget.repository.findConflictFiles();
      if (!mounted) return;
      if (!_samePaths(conflicts, _conflictPaths)) {
        setState(() => _conflictPaths = conflicts);
      }
    } on Object {
      // A temporary filesystem problem should not interrupt normal use.
    } finally {
      _checkingConflicts = false;
    }
  }

  bool _samePaths(List<String> first, List<String> second) {
    if (first.length != second.length) return false;
    for (var i = 0; i < first.length; i++) {
      if (first[i] != second[i]) return false;
    }
    return true;
  }

  Future<void> _reviewSyncConflicts() async {
    if (_saving || _reviewingConflicts || _conflictPaths.isEmpty) return;
    setState(() => _reviewingConflicts = true);
    try {
      for (final conflictPath in List<String>.of(_conflictPaths)) {
        if (!mounted) return;
        final password = await showDialog<String>(
          context: context,
          barrierDismissible: false,
          builder: (context) => _ConflictPasswordDialog(
            fileName: File(conflictPath).uri.pathSegments.last,
          ),
        );
        if (password == null || !mounted) return;

        late final ConflictMergePreview preview;
        try {
          preview = await widget.repository.previewConflict(
            conflictPath: conflictPath,
            password: password,
          );
        } on VaultConflictMismatchException {
          _showWorkspaceMessage(
            'Esta copia no pertenece a la misma bóveda; no se ha combinado.',
          );
          continue;
        } on VaultExternalModificationException {
          _showWorkspaceMessage(
            'La bóveda cambió en el disco. Bloquéala y vuelve a abrirla antes de fusionar.',
          );
          return;
        } on Object {
          _showWorkspaceMessage(
            'No se pudo abrir la copia de conflicto. Comprueba que usa la misma contraseña maestra.',
          );
          continue;
        }

        if (!mounted) return;
        final shouldMerge = await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (context) => _ConflictMergeDialog(preview: preview),
        );
        if (shouldMerge != true || !mounted) return;

        try {
          final result = await widget.repository.mergeConflict(
            preview: preview,
            password: password,
          );
          await _refreshConflicts();
          _showWorkspaceMessage(
            result.archivedConflictCopy
                ? 'Fusión guardada. La copia original se ha conservado.'
                : 'Fusión guardada. La copia de conflicto sigue en su carpeta.',
          );
          if (mounted) {
            setState(() {
              _selected = null;
              _section = _VaultSection.all;
            });
          }
        } on VaultExternalModificationException {
          _showWorkspaceMessage(
            'El archivo cambió durante la revisión. No se sobrescribió; vuelve a abrir la bóveda y revisa la copia otra vez.',
          );
          if (mounted) widget.onLock();
          return;
        } on Object {
          _showWorkspaceMessage(
            'No se pudo guardar la fusión. La bóveda guardada sigue intacta.',
          );
          return;
        }
      }
    } finally {
      if (mounted) setState(() => _reviewingConflicts = false);
    }
  }

  void _showWorkspaceMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  List<KdbxEntry> get _visibleEntries {
    final repository = widget.repository;
    final source = switch (_section) {
      _VaultSection.all => repository.entries,
      _VaultSection.favorites =>
        repository.entries.where(repository.isFavorite).toList(),
      _VaultSection.trash => repository.deletedEntries,
    };
    final query = _search.text.trim().toLowerCase();
    if (query.isEmpty) return source;
    return source.where((entry) {
      final searchable = [
        repository.field(entry, 'Title'),
        repository.field(entry, 'UserName'),
        repository.field(entry, 'URL'),
        repository.field(entry, 'Tags'),
      ].join(' ').toLowerCase();
      return searchable.contains(query);
    }).toList(growable: false);
  }

  Future<void> _editEntry([KdbxEntry? entry]) async {
    final draft = await showDialog<EntryDraft>(
      context: context,
      builder: (context) => _EntryEditor(
        repository: widget.repository,
        entry: entry,
      ),
    );
    if (draft == null || !mounted) return;
    await _performSave(() async {
      final saved = await widget.repository.putEntry(
        existing: entry,
        title: draft.title,
        username: draft.username,
        password: draft.password,
        url: draft.url,
        notes: draft.notes,
        tags: draft.tags,
        favorite: draft.favorite,
      );
      if (!mounted) return;
      setState(() => _selected = saved);
    });
  }

  Future<void> _deleteEntry(KdbxEntry entry) async {
    final confirmed = await _confirm(
      title: 'Mover a la papelera',
      message: 'Podrás restaurarla más tarde.',
      action: 'Mover',
    );
    if (!confirmed || !mounted) return;
    await _performSave(() async {
      await widget.repository.moveToRecycleBin(entry);
      if (!mounted) return;
      setState(() {
        _selected = _visibleEntries.isEmpty ? null : _visibleEntries.first;
      });
    });
  }

  Future<void> _restoreEntry(KdbxEntry entry) async {
    await _performSave(() async {
      final restored = await widget.repository.restore(entry);
      if (!mounted) return;
      setState(() {
        _selected = restored;
        _section = _VaultSection.all;
      });
    });
  }

  Future<void> _permanentlyDelete(KdbxEntry entry) async {
    final confirmed = await _confirm(
      title: 'Borrar para siempre',
      message: 'Esta acción no se puede deshacer.',
      action: 'Borrar',
    );
    if (!confirmed || !mounted) return;
    await _performSave(() async {
      await widget.repository.permanentlyDelete(entry);
      if (!mounted) return;
      setState(() => _selected = null);
    });
  }

  Future<bool> _confirm({
    required String title,
    required String message,
    required String action,
  }) async {
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(title),
            content: Text(message),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(action),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _performSave(Future<void> Function() action) async {
    if (_saving || _reviewingConflicts) return;
    setState(() => _saving = true);
    try {
      await action();
    } on VaultExternalModificationException {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text(
                'La bóveda cambió fuera de Serein. No se sobrescribió; bloquéala y vuelve a abrirla.',
              ),
            ),
          );
        widget.onLock();
      }
    } on VaultExportException {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: const Text(
                'Los cambios están guardados en el dispositivo, pero falta actualizar el archivo elegido.',
              ),
              action: SnackBarAction(
                label: 'Reintentar',
                onPressed: _retryExternalExport,
              ),
            ),
          );
      }
    } on Object {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text(
                'No se pudo guardar. La última versión guardada sigue intacta.',
              ),
            ),
          );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _saveRecoveryCopy() async {
    final path = widget.repository.path;
    if (_saving || path == null) return;
    setState(() => _saving = true);
    try {
      final saved = await FileDialogs.saveRecoveryCopy(path);
      if (saved && mounted) _showWorkspaceMessage('Copia cifrada guardada.');
    } on Object {
      if (mounted) _showWorkspaceMessage('No se pudo guardar la copia. Elige un archivo nuevo.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _retryExternalExport() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await widget.repository.retryExternalExport();
      if (mounted) _showWorkspaceMessage('Archivo actualizado.');
    } on Object {
      if (mounted) {
        _showWorkspaceMessage(
          'No se pudo actualizar el archivo. Comprueba el acceso y vuelve a intentarlo.',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final entries = _visibleEntries;
    final selectedIsVisible = entries.contains(_selected);
    final selected = selectedIsVisible ? _selected : null;
    final width = MediaQuery.sizeOf(context).width;
    final mobileLayout = width < 600;
    final showDetails = width >= 1000;

    return Scaffold(
          bottomNavigationBar: mobileLayout
              ? _VaultBottomNavigation(
                  section: _section,
                  onSelect: (section) => setState(() {
                    _section = section;
                    _selected = null;
                  }),
                )
              : null,
          floatingActionButton: mobileLayout && _section != _VaultSection.trash
              ? FloatingActionButton(
                  onPressed: _saving ? null : () => _editEntry(),
                  tooltip: 'Nueva entrada',
                  child: const Icon(Icons.add_rounded),
                )
              : null,
          body: SafeArea(
            child: Row(
              children: [
                if (!mobileLayout) ...[
                  _SideRail(
                    section: _section,
                    onSelect: (section) => setState(() {
                      _section = section;
                      _selected = null;
                    }),
                  ),
                  const VerticalDivider(width: 1),
                ],
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      mobileLayout
                          ? 16
                          : width < 700
                              ? 20
                              : 34,
                      20,
                      mobileLayout ? 16 : 26,
                      16,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    switch (_section) {
                                      _VaultSection.all => 'Tus claves',
                                      _VaultSection.favorites => 'Favoritas',
                                      _VaultSection.trash => 'Papelera',
                                    },
                                    style: Theme.of(context)
                                        .textTheme
                                        .headlineMedium
                                        ?.copyWith(fontSize: mobileLayout ? 28 : 32),
                                  ),
                                  const SizedBox(height: 5),
                                  Text(
                                    '${entries.length} ${entries.length == 1 ? 'elemento' : 'elementos'} · guardado local',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onSurfaceVariant,
                                        ),
                                  ),
                                ],
                              ),
                            ),
                            if (!mobileLayout) ...[IconButton.filledTonal(
                              tooltip: 'Cambiar tema',
                              onPressed: widget.onToggleTheme,
                              icon: Icon(
                                widget.themeMode == ThemeMode.dark
                                    ? Icons.light_mode_rounded
                                    : Icons.dark_mode_rounded,
                              ),
                            ),
                            const SizedBox(width: 8),
                            IconButton.filledTonal(
                              tooltip: 'Personalización',
                              onPressed: widget.onCustomize,
                              icon: const Icon(Icons.palette_outlined),
                            ),
                            if (Platform.isAndroid &&
                                (widget.biometricAvailable ||
                                    widget.biometricEnabled)) ...[
                              const SizedBox(width: 8),
                              IconButton.filledTonal(
                                tooltip: widget.biometricEnabled
                                    ? 'Desactivar huella'
                                    : 'Activar huella',
                                onPressed: _saving
                                    ? null
                                    : widget.biometricEnabled
                                        ? widget.onDisableBiometric
                                        : widget.onEnableBiometric,
                                icon: Icon(
                                  widget.biometricEnabled
                                      ? Icons.fingerprint_rounded
                                      : Icons.fingerprint_outlined,
                                ),
                              ),
                            ],
                            if (Platform.isAndroid) ...[
                              const SizedBox(width: 8),
                              IconButton.filledTonal(
                                tooltip: widget.autofillEnabled
                                    ? 'Autocompletado de Serein activado'
                                    : widget.autofillSupported
                                        ? 'Activar autocompletado de Serein'
                                        : 'Autocompletado no disponible en este teléfono',
                                onPressed: widget.onConfigureAutofill,
                                icon: Icon(
                                  widget.autofillEnabled
                                      ? Icons.key_rounded
                                      : Icons.key_outlined,
                                ),
                              ),
                            ],
                            ],
                            if (mobileLayout)
                              PopupMenuButton<String>(
                                tooltip: 'Más opciones',
                                icon: const Icon(Icons.more_vert_rounded),
                                onSelected: (value) {
                                  switch (value) {
                                    case 'theme':
                                      widget.onToggleTheme();
                                    case 'custom':
                                      widget.onCustomize();
                                    case 'fingerprint':
                                      if (!_saving) {
                                        if (widget.biometricEnabled) {
                                          widget.onDisableBiometric();
                                        } else {
                                          widget.onEnableBiometric();
                                        }
                                      }
                                    case 'autofill':
                                      widget.onConfigureAutofill();
                                  }
                                },
                                itemBuilder: (_) => [
                                  const PopupMenuItem<String>(
                                      value: 'theme', child: Text('Cambiar tema')),
                                  const PopupMenuItem<String>(
                                      value: 'custom', child: Text('Personalización')),
                                  if (Platform.isAndroid &&
                                      (widget.biometricAvailable ||
                                          widget.biometricEnabled))
                                    PopupMenuItem<String>(
                                        value: 'fingerprint',
                                        child: Text(widget.biometricEnabled
                                            ? 'Desactivar huella'
                                            : 'Activar huella')),
                                  if (Platform.isAndroid)
                                    PopupMenuItem<String>(
                                        value: 'autofill',
                                        child: Text(widget.autofillEnabled
                                            ? 'Autocompletado activado'
                                            : 'Activar autocompletado')),
                                ],
                              ),
                            const SizedBox(width: 8),
                            IconButton.filledTonal(
                              tooltip: 'Bloquear bóveda',
                              onPressed: widget.onLock,
                              icon: const Icon(Icons.lock_outline_rounded),
                            ),
                          ],
                        ),
                        if (_conflictPaths.isNotEmpty) ...[
                          const SizedBox(height: 14),
                          _SyncConflictBanner(
                            count: _conflictPaths.length,
                            busy: _reviewingConflicts,
                            onReview: _reviewSyncConflicts,
                          ),
                        ],
                        if (widget.repository.exportPending)
                          Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
                            const Text('Copia privada pendiente de exportar.'),
                            TextButton(onPressed: _saving ? null : _retryExternalExport,
                                child: const Text('Reintentar')),
                            TextButton(
                              onPressed: _saving ? null : _saveRecoveryCopy,
                              child: const Text('Guardar una copia aparte'),
                            ),
                          ]),
                        const SizedBox(height: 24),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _search,
                                onChanged: (_) => setState(() {}),
                                decoration: const InputDecoration(
                                  hintText: 'Buscar título, cuenta o etiqueta',
                                  prefixIcon: Icon(Icons.search_rounded),
                                ),
                              ),
                            ),
                            if (_section != _VaultSection.trash && !mobileLayout) ...[
                              const SizedBox(width: 12),
                              FilledButton.icon(
                                onPressed: _saving ? null : () => _editEntry(),
                                icon: const Icon(Icons.add_rounded),
                                label: const Text('Nueva entrada'),
                              ),
                            ],
                          ],
                        ),
                        if (_saving) ...[
                          const SizedBox(height: 10),
                          const LinearProgressIndicator(),
                        ],
                        const SizedBox(height: 20),
                        Expanded(
                          child: Row(
                            children: [
                              Expanded(
                                flex: showDetails ? 5 : 1,
                                child: _EntryList(
                                  entries: entries,
                                  searching: _search.text.trim().isNotEmpty,
                                  repository: widget.repository,
                                  selected: selected,
                                  section: _section,
                                  onSelect: (entry) {
                                    if (showDetails) {
                                      setState(() => _selected = entry);
                                    } else {
                                      _showEntrySheet(entry);
                                    }
                                  },
                                ),
                              ),
                              if (showDetails) ...[
                                const SizedBox(width: 20),
                                Expanded(
                                  flex: 7,
                                  child: _EntryDetails(
                                    key: ValueKey(selected?.uuid),
                                    entry: selected,
                                    repository: widget.repository,
                                    section: _section,
                                    onEdit: selected == null
                                        ? null
                                        : () => _editEntry(selected),
                                    onDelete: selected == null
                                        ? null
                                        : () => _deleteEntry(selected),
                                    onRestore: selected == null
                                        ? null
                                        : () => _restoreEntry(selected),
                                    onPermanentDelete: selected == null
                                        ? null
                                        : () => _permanentlyDelete(selected),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
    );
  }

  Future<void> _showEntrySheet(KdbxEntry entry) async {
    await showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620, maxHeight: 720),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: _EntryDetails(
              entry: entry,
              repository: widget.repository,
              section: _section,
              onEdit: _section == _VaultSection.trash
                  ? null
                  : () {
                      Navigator.pop(context);
                      _editEntry(entry);
                    },
              onDelete: _section == _VaultSection.trash
                  ? null
                  : () {
                      Navigator.pop(context);
                      _deleteEntry(entry);
                    },
              onRestore: _section == _VaultSection.trash
                  ? () {
                      Navigator.pop(context);
                      _restoreEntry(entry);
                    }
                  : null,
              onPermanentDelete: _section == _VaultSection.trash
                  ? () {
                      Navigator.pop(context);
                      _permanentlyDelete(entry);
                    }
                  : null,
            ),
          ),
        ),
      ),
    );
  }
}

class _SyncConflictBanner extends StatelessWidget {
  const _SyncConflictBanner({
    required this.count,
    required this.busy,
    required this.onReview,
  });

  final int count;
  final bool busy;
  final VoidCallback onReview;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: scheme.tertiaryContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(Icons.sync_problem_rounded, color: scheme.onTertiaryContainer),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              count == 1
                  ? 'Syncthing encontró una copia con cambios simultáneos.'
                  : 'Syncthing encontró $count copias con cambios simultáneos.',
              style: TextStyle(color: scheme.onTertiaryContainer),
            ),
          ),
          const SizedBox(width: 12),
          FilledButton.tonal(
            onPressed: busy ? null : onReview,
            child: Text(busy ? 'Revisando…' : 'Revisar'),
          ),
        ],
      ),
    );
  }
}

class _ConflictPasswordDialog extends StatefulWidget {
  const _ConflictPasswordDialog({required this.fileName});

  final String fileName;

  @override
  State<_ConflictPasswordDialog> createState() =>
      _ConflictPasswordDialogState();
}

class _ConflictPasswordDialogState extends State<_ConflictPasswordDialog> {
  final _controller = TextEditingController();
  bool _showPassword = false;

  @override
  void dispose() {
    _controller.clear();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Abrir copia de conflicto'),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Archivo: ${widget.fileName}'),
            const SizedBox(height: 14),
            TextField(
              controller: _controller,
              autofocus: true,
              obscureText: !_showPassword,
              enableSuggestions: false,
              autocorrect: false,
              enableIMEPersonalizedLearning: false,
              decoration: InputDecoration(
                labelText: 'Contraseña maestra',
                suffixIcon: IconButton(
                  tooltip: _showPassword ? 'Ocultar' : 'Mostrar',
                  onPressed: () =>
                      setState(() => _showPassword = !_showPassword),
                  icon: Icon(
                    _showPassword
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                  ),
                ),
              ),
              onSubmitted: (_) => _submit(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _submit,
          child: const Text('Comparar'),
        ),
      ],
    );
  }

  void _submit() {
    if (_controller.text.isEmpty) return;
    Navigator.pop(context, _controller.text);
  }
}

class _ConflictMergeDialog extends StatelessWidget {
  const _ConflictMergeDialog({required this.preview});

  final ConflictMergePreview preview;

  String _formatDate(DateTime? date) {
    if (date == null) return '—';
    final local = date.toLocal();
    final month = local.month.toString().padLeft(2, '0');
    final day = local.day.toString().padLeft(2, '0');
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '${local.year}-$month-$day $hour:$minute';
  }

  String _description(ConflictEntryChange change) => switch (change.kind) {
        ConflictEntryChangeKind.incoming => 'Se añadirá desde la copia',
        ConflictEntryChangeKind.remoteNewer =>
          'La copia sincronizada es más reciente',
        ConflictEntryChangeKind.localNewer =>
          'La bóveda actual es más reciente',
        ConflictEntryChangeKind.sameTimeConflict =>
          'Se conserva la versión actual. La otra queda en la copia archivada.',
        ConflictEntryChangeKind.remoteDeletion =>
          'La eliminación de la copia es más reciente',
        ConflictEntryChangeKind.restoredAfterLocalDelete =>
          'La copia contiene una versión posterior a la eliminación; se restaurará',
        ConflictEntryChangeKind.localDeletionWins =>
          'Se conserva la eliminación más reciente de esta bóveda',
      };

  @override
  Widget build(BuildContext context) {
    final totalChanges = preview.changes.length + preview.remoteDeletions;
    return AlertDialog(
      title: const Text('Revisar cambios'),
      content: SizedBox(
        width: 560,
        height: 460,
        child: Column(
          mainAxisSize: MainAxisSize.max,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Se comparan las entradas por su identificador único. En cada entrada modificada prevalece la versión con fecha posterior; la versión anterior se conserva en el historial.',
            ),
            const SizedBox(height: 14),
            Text(
              '${preview.incomingCount} nuevas · ${preview.remoteNewerCount} más recientes en la copia · ${preview.localNewerCount} más recientes aquí · ${preview.sameTimeCount} con la misma fecha · ${preview.remoteDeletions} eliminaciones · ${preview.restoredAfterLocalDeleteCount} restauraciones · ${preview.localDeletionWinsCount} eliminaciones locales conservadas',
              style: Theme.of(context).textTheme.labelLarge,
            ),
            const SizedBox(height: 12),
            if (totalChanges == 0)
              const Text('No hay cambios de entrada que mostrar.'),
            if (preview.changes.isNotEmpty)
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: preview.changes.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final change = preview.changes[index];
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(switch (change.kind) {
                        ConflictEntryChangeKind.incoming =>
                          Icons.call_received_rounded,
                        ConflictEntryChangeKind.remoteNewer =>
                          Icons.cloud_download_outlined,
                        ConflictEntryChangeKind.localNewer =>
                          Icons.save_outlined,
                        ConflictEntryChangeKind.sameTimeConflict =>
                          Icons.compare_arrows_rounded,
                        ConflictEntryChangeKind.remoteDeletion =>
                          Icons.delete_outline_rounded,
                        ConflictEntryChangeKind.restoredAfterLocalDelete =>
                          Icons.restore_rounded,
                        ConflictEntryChangeKind.localDeletionWins =>
                          Icons.delete_sweep_outlined,
                      }),
                      title: Text(
                        change.title.isEmpty
                            ? 'Entrada sin título'
                            : change.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        '${_description(change)}\n'
                        'Actual: ${_formatDate(change.localModified)} · '
                        'Copia: ${_formatDate(change.remoteModified)}',
                      ),
                      isThreeLine: true,
                    );
                  },
                ),
              ),
            if (preview.remoteDeletions > 0) ...[
              const SizedBox(height: 10),
              Text(
                'También se aplicarán ${preview.remoteDeletions} eliminaciones registradas en la copia.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Ahora no'),
        ),
        FilledButton.icon(
          onPressed: () => Navigator.pop(context, true),
          icon: const Icon(Icons.merge_type_rounded),
          label: const Text('Fusionar entradas'),
        ),
      ],
    );
  }
}

class _VaultBottomNavigation extends StatelessWidget {
  const _VaultBottomNavigation({
    required this.section,
    required this.onSelect,
  });

  final _VaultSection section;
  final ValueChanged<_VaultSection> onSelect;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(30),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
          child: NavigationBar(
      backgroundColor: Theme.of(context).colorScheme.surfaceContainerHigh.withValues(alpha: 0.82),
      selectedIndex: section.index,
      onDestinationSelected: (index) => onSelect(_VaultSection.values[index]),
      destinations: const [
        NavigationDestination(
          icon: Icon(Icons.key_outlined),
          selectedIcon: Icon(Icons.key_rounded),
          label: 'Todas',
        ),
        NavigationDestination(
          icon: Icon(Icons.star_border_rounded),
          selectedIcon: Icon(Icons.star_rounded),
          label: 'Favoritas',
        ),
        NavigationDestination(
          icon: Icon(Icons.delete_outline_rounded),
          selectedIcon: Icon(Icons.delete_rounded),
          label: 'Papelera',
        ),
      ],
          ),
        ),
      ),
    );
  }
}

class _SideRail extends StatelessWidget {
  const _SideRail({required this.section, required this.onSelect});
  final _VaultSection section;
  final ValueChanged<_VaultSection> onSelect;

  @override
  Widget build(BuildContext context) {
    return NavigationRail(
      minWidth: 88,
      selectedIndex: section.index,
      onDestinationSelected: (index) => onSelect(_VaultSection.values[index]),
      labelType: NavigationRailLabelType.all,
      leading: Padding(
        padding: const EdgeInsets.only(top: 22, bottom: 28),
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.primaryContainer,
            borderRadius: BorderRadius.circular(15),
          ),
          child: Icon(
            Icons.shield_moon_outlined,
            color: Theme.of(context).colorScheme.onPrimaryContainer,
          ),
        ),
      ),
      destinations: const [
        NavigationRailDestination(
          icon: Icon(Icons.key_outlined),
          selectedIcon: Icon(Icons.key_rounded),
          label: Text('Todas'),
        ),
        NavigationRailDestination(
          icon: Icon(Icons.star_border_rounded),
          selectedIcon: Icon(Icons.star_rounded),
          label: Text('Favoritas'),
        ),
        NavigationRailDestination(
          icon: Icon(Icons.delete_outline_rounded),
          selectedIcon: Icon(Icons.delete_rounded),
          label: Text('Papelera'),
        ),
      ],
    );
  }
}

class _EntryList extends StatelessWidget {
  const _EntryList({
    required this.entries,
    required this.searching,
    required this.repository,
    required this.selected,
    required this.section,
    required this.onSelect,
  });

  final List<KdbxEntry> entries;
  final bool searching;
  final VaultRepository repository;
  final KdbxEntry? selected;
  final _VaultSection section;
  final ValueChanged<KdbxEntry> onSelect;

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) {
      return _EmptyList(section: section, searching: searching);
    }
    return ListView.separated(
      padding: const EdgeInsets.only(bottom: 88),
      itemCount: entries.length,
      separatorBuilder: (_, __) => const SizedBox(height: 9),
      itemBuilder: (context, index) {
        final entry = entries[index];
        final title = repository.field(entry, 'Title');
        final username = repository.field(entry, 'UserName');
        final selectedHere = entry == selected;
        final tags = repository
            .field(entry, 'Tags')
            .split(',')
            .map((tag) => tag.trim())
            .where((tag) => tag.isNotEmpty)
            .take(2)
            .toList();
        return _GlassPanel(
          selected: selectedHere,
          child: InkWell(
            borderRadius: BorderRadius.circular(22),
            onTap: () => onSelect(entry),
            child: Padding(
              padding: const EdgeInsets.all(15),
              child: Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: selectedHere
                          ? Theme.of(context).colorScheme.surface
                          : Theme.of(context).colorScheme.secondaryContainer,
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: Icon(
                      Icons.key_rounded,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                title.isEmpty ? 'Sin título' : title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                            if (repository.isFavorite(entry) &&
                                section != _VaultSection.trash)
                              Icon(
                                Icons.star_rounded,
                                size: 17,
                                color: Theme.of(context).colorScheme.tertiary,
                              ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          username.isEmpty ? 'Sin usuario' : username,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style:
                              Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                        ),
                        if (tags.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 5,
                            children: tags
                                .map((tag) => _TagChip(label: tag))
                                .toList(),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _EntryDetails extends StatefulWidget {
  const _EntryDetails({
    required this.entry,
    required this.repository,
    required this.section,
    required this.onEdit,
    required this.onDelete,
    required this.onRestore,
    required this.onPermanentDelete,
    super.key,
  });

  final KdbxEntry? entry;
  final VaultRepository repository;
  final _VaultSection section;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  final VoidCallback? onRestore;
  final VoidCallback? onPermanentDelete;

  @override
  State<_EntryDetails> createState() => _EntryDetailsState();
}

class _EntryDetailsState extends State<_EntryDetails> {
  bool _showPassword = false;

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    if (entry == null) {
      return Card(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.auto_awesome_outlined,
                size: 36,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(height: 14),
              Text(
                'Detalles de la entrada',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 6),
              Text(
                'Selecciona una entrada para ver sus detalles.',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      );
    }
    final repository = widget.repository;
    final title = repository.field(entry, 'Title');
    final tags = repository
        .field(entry, 'Tags')
        .split(',')
        .map((tag) => tag.trim())
        .where((tag) => tag.isNotEmpty)
        .toList();

    return Card(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(26),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 58,
                  height: 58,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.secondaryContainer,
                    borderRadius: BorderRadius.circular(19),
                  ),
                  child: Icon(
                    Icons.key_rounded,
                    size: 27,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title.isEmpty ? 'Sin título' : title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              fontSize: 23,
                            ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        widget.section == _VaultSection.trash
                            ? 'En la papelera'
                            : 'Inicio de sesión',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                      ),
                    ],
                  ),
                ),
                if (widget.onEdit != null)
                  IconButton(
                    tooltip: 'Editar entrada',
                    onPressed: widget.onEdit,
                    icon: const Icon(Icons.edit_outlined),
                  ),
                PopupMenuButton<String>(
                  tooltip: 'Más acciones',
                  onSelected: (value) {
                    if (value == 'delete') widget.onDelete?.call();
                    if (value == 'restore') widget.onRestore?.call();
                    if (value == 'permanent') {
                      widget.onPermanentDelete?.call();
                    }
                  },
                  itemBuilder: (context) => [
                    if (widget.onDelete != null)
                      const PopupMenuItem(
                        value: 'delete',
                        child: Text('Mover a la papelera'),
                      ),
                    if (widget.onRestore != null)
                      const PopupMenuItem(
                        value: 'restore',
                        child: Text('Restaurar'),
                      ),
                    if (widget.onPermanentDelete != null)
                      const PopupMenuItem(
                        value: 'permanent',
                        child: Text('Borrar para siempre'),
                      ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 28),
            const Divider(),
            const SizedBox(height: 8),
            _DetailLine(
              label: 'Usuario',
              value: repository.field(entry, 'UserName'),
              icon: Icons.person_outline_rounded,
              trailing: IconButton(
                tooltip: 'Copiar usuario',
                onPressed: repository.field(entry, 'UserName').isEmpty
                    ? null
                    : () => _copyToClipboard(
                          context,
                          repository.field(entry, 'UserName'),
                          'Usuario copiado. Se borrará del portapapeles en 30 segundos.',
                        ),
                icon: const Icon(Icons.content_copy_rounded),
              ),
            ),
            _DetailLine(
              label: 'Contraseña',
              value: _showPassword
                  ? repository.field(entry, 'Password')
                  : '••••••••••••',
              icon: Icons.password_rounded,
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Copiar contraseña',
                    onPressed: () => _copyToClipboard(
                      context,
                      repository.field(entry, 'Password'),
                      'Contraseña copiada. Se borrará del portapapeles en 30 segundos.',
                    ),
                    icon: const Icon(Icons.content_copy_rounded),
                  ),
                  IconButton(
                    tooltip: _showPassword ? 'Ocultar' : 'Mostrar',
                    onPressed: () =>
                        setState(() => _showPassword = !_showPassword),
                    icon: Icon(
                      _showPassword
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                    ),
                  ),
                ],
              ),
            ),
            _DetailLine(
              label: 'Sitio web',
              value: repository.field(entry, 'URL'),
              icon: Icons.language_rounded,
            ),
            if (repository.field(entry, 'Notes').isNotEmpty)
              _DetailLine(
                label: 'Notas',
                value: repository.field(entry, 'Notes'),
                icon: Icons.notes_rounded,
                multiline: true,
              ),
            if (tags.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                'ETIQUETAS',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      letterSpacing: 1.3,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: tags.map((tag) => _TagChip(label: tag)).toList(),
              ),
            ],
            const SizedBox(height: 20),
            if (widget.section == _VaultSection.trash)
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: widget.onRestore,
                      icon: const Icon(Icons.restore_rounded),
                      label: const Text('Restaurar'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  IconButton.filledTonal(
                    tooltip: 'Borrar para siempre',
                    onPressed: widget.onPermanentDelete,
                    icon: const Icon(Icons.delete_forever_outlined),
                  ),
                ],
              )
            else
              FilledButton.tonalIcon(
                onPressed: widget.onEdit,
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Editar entrada'),
              ),
          ],
        ),
      ),
    );
  }
}

class _DetailLine extends StatelessWidget {
  const _DetailLine({
    required this.label,
    required this.value,
    required this.icon,
    this.trailing,
    this.multiline = false,
  });

  final String label;
  final String value;
  final IconData icon;
  final Widget? trailing;
  final bool multiline;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        crossAxisAlignment:
            multiline ? CrossAxisAlignment.start : CrossAxisAlignment.center,
        children: [
          Icon(icon, size: 19, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 12),
          SizedBox(
            width: 100,
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
          ),
          Expanded(
            child: SelectableText(
              value.isEmpty ? '—' : value,
              maxLines: multiline ? 5 : 2,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                height: multiline ? 1.45 : null,
              ),
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

class _TagChip extends StatelessWidget {
  const _TagChip({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.tertiaryContainer,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: Theme.of(context).colorScheme.onTertiaryContainer,
            ),
      ),
    );
  }
}

class _EmptyList extends StatelessWidget {
  const _EmptyList({required this.section, required this.searching});
  final _VaultSection section;
  final bool searching;

  @override
  Widget build(BuildContext context) {
    final text = searching ? 'Ninguna entrada coincide con la búsqueda.' : switch (section) {
      _VaultSection.all => 'Tu primera clave empieza aquí.',
      _VaultSection.favorites =>
        'Marca una entrada con la estrella para verla aquí.',
      _VaultSection.trash => 'La papelera está vacía.',
    };
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              section == _VaultSection.trash
                  ? Icons.delete_outline_rounded
                  : Icons.auto_awesome_outlined,
              size: 34,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(height: 12),
            Text(
              text,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CustomizationDialog extends StatefulWidget {
  const _CustomizationDialog({
    required this.settings,
    required this.onChanged,
  });

  final AppCustomization settings;
  final ValueChanged<AppCustomization> onChanged;

  @override
  State<_CustomizationDialog> createState() => _CustomizationDialogState();
}

class _CustomizationDialogState extends State<_CustomizationDialog> {
  late AppCustomization _settings = widget.settings;
  final _themeName = TextEditingController();
  final _customColor = TextEditingController();

  @override
  void dispose() {
    _themeName.dispose();
    _customColor.dispose();
    super.dispose();
  }

  static const _palettes = <(String, int)>[
    ('Cristal', 0xFF6D6870),
    ('Azul', 0xFF3977C5),
    ('Cielo', 0xFF4A9BC3),
    ('Salvia', 0xFF4E766F),
    ('Océano', 0xFF356B8C),
    ('Lavanda', 0xFF7462A6),
    ('Violeta', 0xFF8A4FAD),
    ('Rosa', 0xFFC65D88),
    ('Cereza', 0xFFB84657),
    ('Terracota', 0xFFB6614D),
    ('Melocotón', 0xFFC87958),
    ('Ámbar', 0xFFB47B2B),
    ('Lima', 0xFF7C963A),
    ('Bosque', 0xFF39835F),
    ('Turquesa', 0xFF328D91),
    ('Pizarra', 0xFF596979),
    ('Grafito', 0xFF55545D),
  ];

  void _update(AppCustomization settings) {
    setState(() => _settings = settings);
    widget.onChanged(settings);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: const Text('Personalización'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Apariencia',
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 10),
              SegmentedButton<AppThemeMode>(
                segments: const [
                  ButtonSegment(
                    value: AppThemeMode.system,
                    label: Text('Sistema'),
                    icon: Icon(Icons.brightness_auto_rounded),
                  ),
                  ButtonSegment(
                    value: AppThemeMode.light,
                    label: Text('Claro'),
                    icon: Icon(Icons.light_mode_rounded),
                  ),
                  ButtonSegment(
                    value: AppThemeMode.dark,
                    label: Text('Oscuro'),
                    icon: Icon(Icons.dark_mode_rounded),
                  ),
                ],
                selected: {_settings.themeMode},
                onSelectionChanged: (values) => _update(
                  _settings.copyWith(themeMode: values.first),
                ),
              ),
              const SizedBox(height: 22),
              Text('Color principal',
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final (name, colorValue) in _palettes)
                    ChoiceChip(
                      avatar: CircleAvatar(
                        backgroundColor: Color(colorValue),
                        radius: 9,
                      ),
                      label: Text(name),
                      selected: _settings.seedColor == colorValue,
                      onSelected: (_) => _update(
                        _settings.copyWith(seedColor: colorValue),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _customColor,
                decoration: InputDecoration(
                  labelText: 'Color personalizado hexadecimal',
                  hintText: 'Por ejemplo, 2481CC',
                  suffixIcon: IconButton(
                    tooltip: 'Aplicar color',
                    icon: const Icon(Icons.check),
                    onPressed: () {
                      final value = _customColor.text.trim().replaceFirst('#', '');
                      final color = int.tryParse(value, radix: 16);
                      if (value.length != 6 || color == null) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Introduce seis caracteres hexadecimales.')),
                        );
                        return;
                      }
                      _update(_settings.copyWith(seedColor: 0xFF000000 | color));
                    },
                  ),
                ),
              ),
              const SizedBox(height: 22),
              Text('Tipografía',
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: _settings.fontFamily,
                decoration:
                    const InputDecoration(labelText: 'Fuente de la app'),
                items: const [
                  DropdownMenuItem(
                    value: 'sans-serif',
                    child: Text('Sans serif — sencilla'),
                  ),
                  DropdownMenuItem(
                    value: 'serif',
                    child: Text('Serif — clásica'),
                  ),
                  DropdownMenuItem(
                    value: 'monospace',
                    child: Text('Monoespaciada — técnica'),
                  ),
                ],
                onChanged: (value) {
                  if (value != null) {
                    _update(_settings.copyWith(fontFamily: value));
                  }
                },
              ),
              const SizedBox(height: 22),
              Text('Forma de botones',
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              SegmentedButton<ButtonShape>(
                segments: const [
                  ButtonSegment(
                    value: ButtonShape.soft,
                    label: Text('Suave'),
                    icon: Icon(Icons.rounded_corner),
                  ),
                  ButtonSegment(
                    value: ButtonShape.rounded,
                    label: Text('Redonda'),
                    icon: Icon(Icons.circle_outlined),
                  ),
                  ButtonSegment(
                    value: ButtonShape.square,
                    label: Text('Recta'),
                    icon: Icon(Icons.crop_square_rounded),
                  ),
                ],
                selected: {_settings.buttonShape},
                onSelectionChanged: (values) => _update(
                  _settings.copyWith(buttonShape: values.first),
                ),
              ),
              const SizedBox(height: 22),
              Text('Vista previa',
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Icon(Icons.key_rounded, color: scheme.primary),
                      const SizedBox(width: 12),
                      const Expanded(child: Text('Mi cuenta de prueba')),
                      FilledButton(
                        onPressed: () {},
                        child: const Text('Guardar'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 22),
              Text('Mis temas', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              TextField(
                controller: _themeName,
                maxLength: 40,
                decoration: InputDecoration(
                  labelText: 'Nombre del tema',
                  suffixIcon: IconButton(
                    tooltip: 'Guardar tema',
                    icon: const Icon(Icons.save_outlined),
                    onPressed: () {
                      final name = _themeName.text.trim();
                      if (name.isEmpty) return;
                      _update(_settings.copyWith(savedThemes: {
                        ..._settings.savedThemes,
                        name: _settings.copyWith(savedThemes: const {}),
                      }));
                      _themeName.clear();
                    },
                  ),
                ),
              ),
              for (final entry in _settings.savedThemes.entries)
                ListTile(
                  title: Text(entry.key),
                  leading: CircleAvatar(backgroundColor: Color(entry.value.seedColor)),
                  onTap: () => _update(entry.value.copyWith(savedThemes: _settings.savedThemes)),
                  trailing: IconButton(
                    tooltip: 'Eliminar tema',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () {
                      final themes = Map<String, AppCustomization>.from(_settings.savedThemes)
                        ..remove(entry.key);
                      _update(_settings.copyWith(savedThemes: themes));
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => _update(AppCustomization.defaults.copyWith(savedThemes: _settings.savedThemes)),
          child: const Text('Restaurar inicial'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Listo'),
        ),
      ],
    );
  }
}

class EntryDraft {
  const EntryDraft({
    required this.title,
    required this.username,
    required this.password,
    required this.url,
    required this.notes,
    required this.tags,
    required this.favorite,
  });

  final String title;
  final String username;
  final String password;
  final String url;
  final String notes;
  final String tags;
  final bool favorite;
}

class _AutofillSelection {
  const _AutofillSelection.entry(this.entry) : generatedPassword = false;
  const _AutofillSelection.generated()
      : entry = null,
        generatedPassword = true;

  final KdbxEntry? entry;
  final bool generatedPassword;
}

class _AutofillPickerDialog extends StatelessWidget {
  const _AutofillPickerDialog({
    required this.target,
    required this.hasPasswordField,
    required this.entries,
    required this.repository,
    this.matchingCount,
  });

  final String target;
  final bool hasPasswordField;
  final List<KdbxEntry> entries;
  final VaultRepository repository;
  final int? matchingCount;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      title: const Row(children: [
        Icon(Icons.password_rounded),
        SizedBox(width: 12),
        Expanded(child: Text('Contraseñas de Serein')),
      ]),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Elige una cuenta para $target'),
              const SizedBox(height: 12),
              if (entries.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    'No hay entradas asociadas a este destino. Para una app, '
                    'añade a la entrada la etiqueta exacta app:nombre.del.paquete.',
                  ),
                ),
              for (var index = 0; index < entries.length; index++) ...[
                if (matchingCount != null && index == 0 && matchingCount! > 0)
                  Text('Sugeridas', style: Theme.of(context).textTheme.labelLarge),
                if (matchingCount != null && index == matchingCount)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text('Todas las contraseñas',
                        style: Theme.of(context).textTheme.labelLarge),
                  ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const CircleAvatar(child: Icon(Icons.key_rounded)),
                  title: Text(repository.field(entries[index], 'Title')),
                  subtitle: Text(repository.field(entries[index], 'UserName')),
                  onTap: () => Navigator.of(context)
                      .pop(_AutofillSelection.entry(entries[index])),
                ),
              ],
              if (hasPasswordField) ...[
                if (entries.isNotEmpty) const Divider(height: 16),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.auto_awesome_rounded),
                  title: const Text('Generar contraseña nueva'),
                  subtitle: const Text(
                      'Genera una contraseña aleatoria de 24 caracteres.'),
                  onTap: () => Navigator.of(context)
                      .pop(const _AutofillSelection.generated()),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
      ],
    );
  }
}

class _EntryEditor extends StatefulWidget {
  const _EntryEditor({required this.repository, required this.entry});
  final VaultRepository repository;
  final KdbxEntry? entry;

  @override
  State<_EntryEditor> createState() => _EntryEditorState();
}

class _EntryEditorState extends State<_EntryEditor> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _username;
  late final TextEditingController _password;
  late final TextEditingController _url;
  late final TextEditingController _notes;
  late final TextEditingController _tags;
  late bool _favorite;
  bool _showPassword = false;

  @override
  void initState() {
    super.initState();
    final entry = widget.entry;
    final repository = widget.repository;
    _title = TextEditingController(
      text: entry == null ? '' : repository.field(entry, 'Title'),
    );
    _username = TextEditingController(
      text: entry == null ? '' : repository.field(entry, 'UserName'),
    );
    _password = TextEditingController(
      text: entry == null
          ? PasswordGenerator.randomPassword()
          : repository.field(entry, 'Password'),
    );
    _url = TextEditingController(
      text: entry == null ? '' : repository.field(entry, 'URL'),
    );
    _notes = TextEditingController(
      text: entry == null ? '' : repository.field(entry, 'Notes'),
    );
    _tags = TextEditingController(
      text: entry == null ? '' : repository.field(entry, 'Tags'),
    );
    _favorite = entry != null && repository.isFavorite(entry);
  }

  @override
  void dispose() {
    for (final controller in [
      _title,
      _username,
      _password,
      _url,
      _notes,
      _tags,
    ]) {
      controller.clear();
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.entry != null;
    return AlertDialog(
      title: Text(editing ? 'Editar entrada' : 'Nueva entrada'),
      content: SizedBox(
        width: 560,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _title,
                  autofocus: true,
                  decoration: const InputDecoration(labelText: 'Título'),
                  validator: (value) => (value ?? '').trim().isEmpty
                      ? 'Escribe un título.'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _username,
                  decoration: const InputDecoration(labelText: 'Usuario'),
                  enableSuggestions: false,
                  autocorrect: false,
                  enableIMEPersonalizedLearning: false,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _password,
                  obscureText: !_showPassword,
                  enableSuggestions: false,
                  autocorrect: false,
                  enableIMEPersonalizedLearning: false,
                  decoration: InputDecoration(
                    labelText: 'Contraseña',
                    suffixIcon: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Generar contraseña',
                          onPressed: _openGenerator,
                          icon: const Icon(Icons.auto_awesome_rounded),
                        ),
                        IconButton(
                          tooltip: 'Copiar contraseña',
                          onPressed: _password.text.isEmpty
                              ? null
                              : () => _copyToClipboard(
                                    context,
                                    _password.text,
                                    'Contraseña copiada. Se borrará del portapapeles en 30 segundos.',
                                  ),
                          icon: const Icon(Icons.content_copy_rounded),
                        ),
                        IconButton(
                          onPressed: () => setState(
                            () => _showPassword = !_showPassword,
                          ),
                          icon: Icon(
                            _showPassword
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _url,
                  decoration: const InputDecoration(labelText: 'URL'),
                  keyboardType: TextInputType.url,
                  enableSuggestions: false,
                  autocorrect: false,
                  enableIMEPersonalizedLearning: false,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _notes,
                  decoration: const InputDecoration(labelText: 'Notas'),
                  minLines: 2,
                  maxLines: 4,
                  enableSuggestions: false,
                  autocorrect: false,
                  enableIMEPersonalizedLearning: false,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _tags,
                  decoration: const InputDecoration(
                    labelText: 'Etiquetas',
                    hintText: 'Separadas por comas',
                  ),
                ),
                const SizedBox(height: 4),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Añadir a favoritas'),
                  value: _favorite,
                  onChanged: (value) => setState(() => _favorite = value),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton.icon(
          onPressed: _submit,
          icon: const Icon(Icons.check_rounded),
          label: const Text('Guardar'),
        ),
      ],
    );
  }

  Future<void> _openGenerator() async {
    final generated = await showDialog<String>(
      context: context,
      builder: (context) => const _PasswordGeneratorDialog(),
    );
    if (generated != null && mounted) {
      setState(() => _password.text = generated);
    }
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    Navigator.pop(
      context,
      EntryDraft(
        title: _title.text,
        username: _username.text,
        password: _password.text,
        url: _url.text,
        notes: _notes.text,
        tags: _tags.text,
        favorite: _favorite,
      ),
    );
  }
}

Future<void> _copyToClipboard(
  BuildContext context,
  String value,
  String confirmation,
) async {
  await ClipboardGuard.instance.copySecret(value);
  HapticFeedback.lightImpact();
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(confirmation)));
}

class _PasswordGeneratorDialog extends StatefulWidget {
  const _PasswordGeneratorDialog();

  @override
  State<_PasswordGeneratorDialog> createState() =>
      _PasswordGeneratorDialogState();
}

class _PasswordGeneratorDialogState extends State<_PasswordGeneratorDialog> {
  bool _passphrase = false;
  int _length = 24;
  int _words = 6;
  bool _lower = true;
  bool _upper = true;
  bool _digits = true;
  bool _symbols = true;
  String _value = '';
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _generate();
  }

  Future<void> _generate() async {
    setState(() => _loading = true);
    try {
      final generated = _passphrase
          ? await PasswordGenerator.passphrase(words: _words)
          : PasswordGenerator.randomPassword(
              length: _length,
              lowercase: _lower,
              uppercase: _upper,
              digits: _digits,
              symbols: _symbols,
            );
      if (mounted) setState(() => _value = generated);
    } on Object {
      if (mounted) _value = 'No se pudo generar. Revisa las opciones.';
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  double get _entropy => _passphrase
      ? PasswordGenerator.passphraseEntropyBits(_words)
      : PasswordGenerator.randomEntropyBits(
          length: _length,
          lowercase: _lower,
          uppercase: _upper,
          digits: _digits,
          symbols: _symbols,
        );

  @override
  Widget build(BuildContext context) {
    final strength = (_entropy / 128).clamp(0.0, 1.0);
    final strengthLabel = _entropy < 60
        ? 'Baja'
        : _entropy < 80
            ? 'Adecuada'
            : _entropy < 110
                ? 'Alta'
                : 'Muy alta';
    return AlertDialog(
      title: const Text('Generar contraseña'),
      content: SizedBox(
        width: 470,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('Aleatoria')),
                  ButtonSegment(value: true, label: Text('Frase')),
                ],
                selected: {_passphrase},
                onSelectionChanged: (value) {
                  setState(() => _passphrase = value.first);
                  _generate();
                },
              ),
              const SizedBox(height: 18),
              if (_passphrase) ...[
                Text('Palabras: $_words'),
                Slider(
                  value: _words.toDouble(),
                  min: 6,
                  max: 10,
                  divisions: 4,
                  label: '$_words',
                  onChanged: (value) => setState(() => _words = value.round()),
                  onChangeEnd: (_) => _generate(),
                ),
                const Text('Usa como mínimo seis palabras al azar.'),
              ] else ...[
                Text('Caracteres: $_length'),
                Slider(
                  value: _length.toDouble(),
                  min: 8,
                  max: 64,
                  divisions: 56,
                  label: '$_length',
                  onChanged: (value) => setState(() => _length = value.round()),
                  onChangeEnd: (_) => _generate(),
                ),
                Wrap(
                  spacing: 8,
                  children: [
                    _option('a-z', _lower, (v) => _lower = v),
                    _option('A-Z', _upper, (v) => _upper = v),
                    _option('0-9', _digits, (v) => _digits = v),
                    _option('Símbolos', _symbols, (v) => _symbols = v),
                  ],
                ),
              ],
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: SelectableText(
                  _loading ? 'Generando…' : _value,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 16),
                ),
              ),
              const SizedBox(height: 12),
              LinearProgressIndicator(value: strength),
              const SizedBox(height: 5),
              Text('Estimación: ${_entropy.round()} bits · $strengthLabel'),
            ],
          ),
        ),
      ),
      actions: [
        TextButton.icon(
          onPressed: _loading ? null : _generate,
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('Otra'),
        ),
        TextButton.icon(
          onPressed: _loading || _value.isEmpty
              ? null
              : () => _copyToClipboard(
                    context,
                    _value,
                    'Contraseña copiada. Se borrará del portapapeles en 30 segundos.',
                  ),
          icon: const Icon(Icons.content_copy_rounded),
          label: const Text('Copiar'),
        ),
        FilledButton(
          onPressed:
              _loading || _value.isEmpty || _value.startsWith('No se pudo')
                  ? null
                  : () => Navigator.pop(context, _value),
          child: const Text('Usar'),
        ),
      ],
    );
  }

  Widget _option(String label, bool selected, ValueChanged<bool> update) =>
      FilterChip(
        label: Text(label),
        selected: selected,
        onSelected: (value) {
          final selectedCount =
              [_lower, _upper, _digits, _symbols].where((item) => item).length;
          if (!value && selected && selectedCount == 1) return;
          setState(() => update(value));
          _generate();
        },
      );
}
