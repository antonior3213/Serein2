import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vault_phase0/services/vault_repository.dart';

void main() {
  test('Las ediciones se conservan al reabrir y respetan cambios externos',
      () async {
    final directory = await Directory.systemTemp.createTemp('serein-test-');
    final file = File('${directory.path}/prueba.kdbx');
    final vault = VaultRepository();
    addTearDown(() async {
      vault.close();
      await directory.delete(recursive: true);
    });

    const master = 'clave ficticia de prueba';
    await vault.create(path: file.path, password: master);
    final entry = await vault.putEntry(
        title: 'Ejemplo',
        username: 'demo',
        password: 'ficticia',
        url: '',
        notes: '',
        tags: 'demo',
        favorite: false);
    await vault.moveToRecycleBin(entry);
    expect(vault.entries, isEmpty);
    await vault.restore(vault.deletedEntries.single);
    vault.close();
    await vault.open(path: file.path, password: master);
    expect(vault.field(vault.entries.single, 'Title'), 'Ejemplo');
    expect(vault.field(vault.entries.single, 'Tags'), 'demo');

    final changed = [...await file.readAsBytes(), 0];
    await file.writeAsBytes(changed);
    await expectLater(vault.moveToRecycleBin(vault.entries.single),
        throwsA(isA<VaultExternalModificationException>()));
    expect(vault.entries, hasLength(1));
    expect(await file.readAsBytes(), changed);

    final pending = vault.save();
    vault.close();
    await expectLater(pending, throwsA(isA<VaultUnavailableException>()));
    expect(vault.isOpen, isFalse);
  }, timeout: const Timeout(Duration(minutes: 3)));
}
