import 'dart:io';

import 'package:tom_kpasslib/tom_kpasslib.dart';

/// Creates and reopens a KDBX file containing fictional data only.
///
/// This is a compatibility check, not a usable password manager or a
/// security audit. Never put real credentials in this demonstration vault.
Future<void> main(List<String> arguments) async {
  final outputPath = arguments.isEmpty ? 'phase0-demo.kdbx' : arguments.first;
  final outputFile = File(outputPath).absolute;

  try {
    final credentials = KdbxCredentials(
      password: ProtectedData.fromString(
        'phase0-demo-only-not-for-real-passwords',
      ),
    );

    final database = KdbxDatabase.create(
      credentials: credentials,
      name: 'Phase 0 compatibility check',
    );

    // Keep the test's KDF choice explicit. KeePassXC will independently
    // confirm the saved KDF and encryption cipher in its database settings.
    database.header.setArgon2(
      type: Argon2Type.argon2id,
      memory: 64 * 1024 * 1024,
      iterations: 3,
      parallelism: 2,
    );

    final sampleEntry = database.createEntry(parent: database.root);
    sampleEntry.fields.addAll({
      'Title': KdbxTextField.fromText(text: 'Fictional example'),
      'UserName': KdbxTextField.fromText(text: 'demo-user@example.invalid'),
      'Password': KdbxTextField.fromText(
        text: 'fictional-example-password',
        protected: true,
      ),
      'URL': KdbxTextField.fromText(text: 'https://example.invalid'),
      'Notes': KdbxTextField.fromText(text: 'Dummy data for phase 0 only.'),
    });

    final bytes = await database.save();
    await outputFile.parent.create(recursive: true);
    await outputFile.writeAsBytes(bytes, flush: true);

    // Reopen using the same library to catch basic write/read failures.
    final reopened = await KdbxDatabase.fromBytes(
      data: await outputFile.readAsBytes(),
      credentials: credentials,
    );
    if (reopened.root.allEntries.length != 1) {
      throw StateError('The saved test entry could not be verified.');
    }

    stdout.writeln('Created and reopened a fictional KDBX test file:');
    stdout.writeln(outputFile.path);
    stdout.writeln('Open it in KeePassXC and verify its encryption settings.');
  } on Object {
    // Do not print exception details that could include sensitive data.
    stderr.writeln(
      'The KDBX compatibility check failed. Share the command output '
      'and the Dart/Flutter versions; do not share any real vault or password.',
    );
    exitCode = 1;
  }
}
