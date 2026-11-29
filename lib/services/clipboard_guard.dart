import 'dart:async';

import 'package:flutter/services.dart';

class ClipboardGuard {
  ClipboardGuard._();

  static final ClipboardGuard instance = ClipboardGuard._();
  static const Duration clearAfter = Duration(seconds: 30);

  Timer? _timer;
  String? _lastCopied;

  Future<void> copySecret(String secret) async {
    _timer?.cancel();
    _lastCopied = secret;
    await Clipboard.setData(ClipboardData(text: secret));
    _timer = Timer(clearAfter, clearIfCurrent);
  }

  Future<void> clearIfCurrent() async {
    _timer?.cancel();
    _timer = null;
    final copied = _lastCopied;
    _lastCopied = null;
    if (copied == null) return;
    try {
      final current = await Clipboard.getData(Clipboard.kTextPlain);
      if (current?.text == copied) {
        await Clipboard.setData(const ClipboardData(text: ''));
      }
    } on Object {
      // Clipboard access can be restricted by the operating system.
    }
  }
}
