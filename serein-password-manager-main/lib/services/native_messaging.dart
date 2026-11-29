import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

class NativeAutofillRequest {
  const NativeAutofillRequest({
    required this.domain,
    required this.hasUsername,
    required this.hasPassword,
  });

  final String domain;
  final bool hasUsername;
  final bool hasPassword;

  factory NativeAutofillRequest.fromJson(Map<String, Object?> json) =>
      NativeAutofillRequest(
        domain: json['domain'] as String? ?? '',
        hasUsername: json['hasUsername'] as bool? ?? false,
        hasPassword: json['hasPassword'] as bool? ?? false,
      );
}

class NativeMessagingSession {
  NativeMessagingSession._(this.request);

  final NativeAutofillRequest request;
  bool _replied = false;

  static const int _maxMessageLength = 1024 * 1024;

  static Future<NativeMessagingSession?> fromArguments(
      List<String> args) async {
    if (!args.contains('--native-messaging')) return null;
    final json = await _readMessage();
    if (json == null || json['action'] != 'fill') {
      await _writeReply(const {'ok': false});
      exit(0);
    }
    final domain = json['domain'];
    final hasUsername = json['hasUsername'];
    final hasPassword = json['hasPassword'];
    if (domain is! String ||
        domain.length > 253 ||
        hasUsername is! bool ||
        hasPassword is! bool ||
        (!hasUsername && !hasPassword)) {
      await _writeReply(const {'ok': false});
      exit(0);
    }
    return NativeMessagingSession._(
      NativeAutofillRequest(
        domain: domain,
        hasUsername: hasUsername,
        hasPassword: hasPassword,
      ),
    );
  }

  Future<void> complete({String? username, String? password}) async {
    if (_replied) return;
    _replied = true;
    await _writeReply({
      'ok': true,
      if (username != null) 'username': username,
      if (password != null) 'password': password,
    });
    exit(0);
  }

  Future<void> cancel() async {
    if (_replied) return;
    _replied = true;
    await _writeReply(const {'ok': false});
    exit(0);
  }

  static Future<Map<String, Object?>?> _readMessage() async {
    final completer = Completer<Map<String, Object?>?>();
    final bytes = <int>[];
    int? expectedLength;
    late final StreamSubscription<List<int>> subscription;
    subscription = stdin.listen(
      (chunk) {
        if (completer.isCompleted) return;
        bytes.addAll(chunk);
        final received = bytes.length;
        if (expectedLength == null && received >= 4) {
          expectedLength = ByteData.sublistView(
            Uint8List.fromList(bytes.sublist(0, 4)),
          ).getUint32(0, Endian.host);
          if (expectedLength! > _maxMessageLength) {
            completer.complete(null);
            unawaited(subscription.cancel());
            return;
          }
        }
        final length = expectedLength;
        if (length != null && bytes.length >= 4 + length) {
          final payload = bytes.sublist(4, 4 + length);
          try {
            final decoded = jsonDecode(utf8.decode(payload));
            if (decoded is Map<String, dynamic>) {
              completer.complete(Map<String, Object?>.from(decoded));
            } else {
              completer.complete(null);
            }
          } on Object {
            completer.complete(null);
          }
          unawaited(subscription.cancel());
        }
      },
      onError: (_) {
        if (!completer.isCompleted) completer.complete(null);
      },
      onDone: () {
        if (!completer.isCompleted) completer.complete(null);
      },
      cancelOnError: true,
    );
    return completer.future;
  }

  static Future<void> _writeReply(Map<String, Object?> message) async {
    final payload = Uint8List.fromList(utf8.encode(jsonEncode(message)));
    final framed = Uint8List(4 + payload.length);
    ByteData.sublistView(framed).setUint32(0, payload.length, Endian.host);
    framed.setRange(4, framed.length, payload);
    stdout.add(framed);
    await stdout.flush();
  }
}
