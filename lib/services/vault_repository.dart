import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:tom_kpasslib/tom_kpasslib.dart';

import 'file_dialogs.dart';

class VaultRepository {
  KdbxDatabase? _database;
  String? _path;
  String? _diskDigest;

  bool get isOpen => _database != null;

  String? get path => _path;

  Future<void> verifyMasterPassword(
    String password, {
    bool verifyExternalDocument = false,
  }) async {
    final database = _requireDatabase();
    final path = _path;
    if (path == null) throw const VaultUnavailableException();
    final bytes = await File(path).readAsBytes();
    final savedDigest = _diskDigest;
    if (savedDigest == null ||
        sha256.convert(bytes).toString() != savedDigest) {
      throw const VaultExternalModificationException();
    }
    if (verifyExternalDocument) await _ensureDiskUnchanged(path);
    final candidate = await _openDatabase(bytes, password);
    if (candidate.root.uuid != database.root.uuid) {
      throw const VaultUnavailableException();
    }
  }

  List<KdbxEntry> get entries {
    final database = _requireDatabase();
    return database.root.allEntries
        .where((entry) => !_isInRecycleBin(database, entry))
        .toList(growable: false);
  }

  List<KdbxEntry> get deletedEntries {
    return _requireDatabase().recycleBin?.allEntries.toList(growable: false) ??
        const <KdbxEntry>[];
  }

  String field(KdbxEntry entry, String name) => entry.fields[name]?.text ?? '';

  Future<List<String>> findConflictFiles() async {
    final path = _path;
    if (path == null) return const [];
    final currentName = File(path).uri.pathSegments.last;
    final extensionStart = currentName.lastIndexOf('.');
    final stem = extensionStart < 0
        ? currentName
        : currentName.substring(0, extensionStart);
    final extension = extensionStart < 0
        ? ''
        : currentName.substring(extensionStart).toLowerCase();
    final conflictPrefix = '${stem.toLowerCase()}.sync-conflict-';
    final parent = File(path).parent;
    if (!await parent.exists()) return const [];
    final conflicts = <String>[];
    await for (final entity in parent.list(followLinks: false)) {
      if (entity is! File) continue;
      final name = entity.uri.pathSegments.last.toLowerCase();
      if (name.startsWith(conflictPrefix) &&
          name.endsWith(extension) &&
          !name.contains('.serein-merged-')) {
        conflicts.add(entity.path);
      }
    }
    conflicts.sort();
    return conflicts;
  }

  Future<ConflictMergePreview> previewConflict({
    required String conflictPath,
    required String password,
  }) async {
    final local = _requireDatabase();
    final localPath = _path;
    if (localPath == null) throw const VaultUnavailableException();
    await _ensureDiskUnchanged(localPath);
    final remoteBytes = await File(conflictPath).readAsBytes();
    final remote = await _openDatabase(remoteBytes, password);
    _checkSameVault(local, remote);
    return _buildPreview(local, remote, conflictPath);
  }

  Future<ConflictMergeResult> mergeConflict({
    required String conflictPath,
    required String password,
  }) async {
    final localPath = _path;
    final localDigest = _diskDigest;
    if (localPath == null || localDigest == null) {
      throw const VaultUnavailableException();
    }
    final localBytes = await File(localPath).readAsBytes();
    if (sha256.convert(localBytes).toString() != localDigest) {
      throw const VaultExternalModificationException();
    }
    final remoteBytes = await File(conflictPath).readAsBytes();
    final remoteDigest = sha256.convert(remoteBytes).toString();
    final local = await _openDatabase(localBytes, password);
    final remote = await _openDatabase(remoteBytes, password);
    _checkSameVault(local, remote);

    // Resolve tombstones by timestamp. The KDBX library otherwise treats every
    // deletion as final, even when the other copy contains a newer edit.
    _applyTombstoneRecency(local, remote);
    // Work on a fresh copy: a failed write must not alter the open in-memory DB.
    local.merge(remote);
    try {
      await _writeDatabase(local, localPath, expectedDigest: localDigest);
    } on VaultExportException {
      _database = local;
      rethrow;
    }
    _database = local;

    var archived = false;
    try {
      final currentConflictBytes = await File(conflictPath).readAsBytes();
      if (sha256.convert(currentConflictBytes).toString() != remoteDigest) {
        return const ConflictMergeResult(archivedConflictCopy: false);
      }
      final archivePath =
          '$conflictPath.serein-merged-${DateTime.now().microsecondsSinceEpoch}.kdbx';
      await File(conflictPath).rename(archivePath);
      archived = true;
    } on Object {
      // The merge is saved; leaving the encrypted source copy is safe.
    }
    return ConflictMergeResult(archivedConflictCopy: archived);
  }

  bool isFavorite(KdbxEntry entry) => field(entry, 'Favorite') == 'true';

  bool isDeleted(KdbxEntry entry) {
    final database = _requireDatabase();
    return _isInRecycleBin(database, entry);
  }

  Future<void> create({required String path, required String password}) async {
    final credentials = KdbxCredentials(
      password: ProtectedData.fromString(password),
    );
    final database = KdbxDatabase.create(
      credentials: credentials,
      name: 'Mi bóveda',
    );
    database.header.setArgon2(
      type: Argon2Type.argon2id,
      memory: 64 * 1024 * 1024,
      iterations: 3,
      parallelism: 2,
    );

    try {
      await _writeDatabase(database, path);
    } on VaultExportException {
      _database = database;
      _path = path;
      rethrow;
    }
    _database = database;
    _path = path;
  }

  Future<void> open({required String path, required String password}) async {
    try {
      final fileBytes = await File(path).readAsBytes();
      final database = await _openDatabase(fileBytes, password);
      _database = database;
      _path = path;
      _diskDigest = sha256.convert(fileBytes).toString();
    } on Object {
      throw const VaultUnavailableException();
    }
  }

  Future<void> save() async {
    final database = _requireDatabase();
    final path = _path;
    if (path == null) throw const VaultUnavailableException();
    await _writeDatabase(database, path, expectedDigest: _diskDigest);
  }

  Future<void> retryExternalExport() async {
    final path = _path;
    if (!Platform.isAndroid || path == null) {
      throw const VaultUnavailableException();
    }
    await FileDialogs.commitVaultFile(path);
  }

  Future<void> putEntry({
    KdbxEntry? existing,
    required String title,
    required String username,
    required String password,
    required String url,
    required String notes,
    required String tags,
    required bool favorite,
  }) async {
    final database = _requireDatabase();
    final entry = existing ?? database.createEntry(parent: database.root);
    if (existing != null) entry.pushHistory();

    entry.fields.addAll({
      'Title': KdbxTextField.fromText(text: title.trim()),
      'UserName': KdbxTextField.fromText(
        text: username.trim(),
        protected: true,
      ),
      'Password': KdbxTextField.fromText(
        text: password,
        protected: true,
      ),
      'URL': KdbxTextField.fromText(text: url.trim()),
      'Notes': KdbxTextField.fromText(text: notes, protected: true),
      'Tags': KdbxTextField.fromText(text: tags.trim()),
      'Favorite': KdbxTextField.fromText(text: favorite.toString()),
    });
    entry.times.touch();
    await save();
  }

  Future<void> moveToRecycleBin(KdbxEntry entry) async {
    _requireDatabase().remove(entry);
    await save();
  }

  Future<void> restore(KdbxEntry entry) async {
    final database = _requireDatabase();
    database.move(item: entry, target: database.root);
    await save();
  }

  Future<void> permanentlyDelete(KdbxEntry entry) async {
    final database = _requireDatabase();
    database.move(item: entry, target: null);
    await save();
  }

  void close() {
    _database = null;
    _path = null;
    _diskDigest = null;
  }

  KdbxDatabase _requireDatabase() {
    final database = _database;
    if (database == null) throw const VaultUnavailableException();
    return database;
  }

  Future<KdbxDatabase> _openDatabase(List<int> bytes, String password) async {
    try {
      return await KdbxDatabase.fromBytes(
        data: bytes,
        credentials: KdbxCredentials(
          password: ProtectedData.fromString(password),
        ),
      );
    } on Object {
      throw const VaultUnavailableException();
    }
  }

  void _checkSameVault(KdbxDatabase local, KdbxDatabase remote) {
    if (local.root.uuid != remote.root.uuid) {
      throw const VaultConflictMismatchException();
    }
  }

  ConflictMergePreview _buildPreview(
    KdbxDatabase local,
    KdbxDatabase remote,
    String conflictPath,
  ) {
    final localEntries = {
      for (final entry in local.root.allEntries) entry.uuid: entry,
    };
    final remoteEntries = {
      for (final entry in remote.root.allEntries) entry.uuid: entry,
    };
    final changes = <ConflictEntryChange>[];
    for (final remoteEntry in remoteEntries.values) {
      final localEntry = localEntries[remoteEntry.uuid];
      final localDeletion = local.deletedObjects[remoteEntry.uuid];
      if (localEntry == null) {
        changes.add(ConflictEntryChange(
          title: field(remoteEntry, 'Title'),
          kind: localDeletion == null
              ? ConflictEntryChangeKind.incoming
              : remoteEntry.times.modification.isAfter(localDeletion)
                  ? ConflictEntryChangeKind.restoredAfterLocalDelete
                  : ConflictEntryChangeKind.localDeletionWins,
          localModified: localDeletion?.time,
          remoteModified: remoteEntry.times.modification.time,
        ));
      } else if (localEntry.times.modification !=
              remoteEntry.times.modification ||
          !_sameEntryFields(localEntry, remoteEntry)) {
        final remoteWins = remoteEntry.times.modification
            .isAfter(localEntry.times.modification);
        changes.add(ConflictEntryChange(
          title: field(remoteWins ? remoteEntry : localEntry, 'Title'),
          kind: localEntry.times.modification
                      .isAtSameMomentAs(remoteEntry.times.modification) &&
                  !_sameEntryFields(localEntry, remoteEntry)
              ? ConflictEntryChangeKind.sameTimeConflict
              : remoteWins
                  ? ConflictEntryChangeKind.remoteNewer
                  : ConflictEntryChangeKind.localNewer,
          localModified: localEntry.times.modification.time,
          remoteModified: remoteEntry.times.modification.time,
        ));
      }
    }
    changes.sort(
      (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
    );
    final localItems = {
      for (final item in local.root.allItems) item.uuid: item,
    };
    for (final deletion in remote.deletedObjects.entries) {
      final localItem = localItems[deletion.key];
      if (localItem == null) continue;
      final localModified = localItem.times.modification.time;
      final kind = deletion.value.isAfter(localItem.times.modification)
          ? ConflictEntryChangeKind.remoteDeletion
          : ConflictEntryChangeKind.localNewer;
      if (localItem is KdbxEntry) {
        changes.add(ConflictEntryChange(
          title: field(localItem, 'Title'),
          kind: kind,
          localModified: localModified,
          remoteModified: deletion.value.time,
        ));
      }
    }
    return ConflictMergePreview(
      conflictPath: conflictPath,
      changes: changes,
      remoteDeletions: changes
          .where(
              (change) => change.kind == ConflictEntryChangeKind.remoteDeletion)
          .length,
    );
  }

  void _applyTombstoneRecency(KdbxDatabase local, KdbxDatabase remote) {
    final localItems = {
      for (final item in local.root.allItems) item.uuid: item,
    };
    final remoteItems = {
      for (final item in remote.root.allItems) item.uuid: item,
    };

    for (final deletion in remote.deletedObjects.entries.toList()) {
      final localItem = localItems[deletion.key];
      if (localItem != null &&
          !deletion.value.isAfter(localItem.times.modification)) {
        remote.deletedObjects.remove(deletion.key);
      }
    }
    for (final deletion in local.deletedObjects.entries.toList()) {
      final remoteItem = remoteItems[deletion.key];
      if (remoteItem != null &&
          remoteItem.times.modification.isAfter(deletion.value)) {
        local.deletedObjects.remove(deletion.key);
      }
    }
  }

  bool _sameEntryFields(KdbxEntry first, KdbxEntry second) {
    if (first.fields.length != second.fields.length ||
        first.binaries.length != second.binaries.length ||
        first.tags?.join('\u0000') != second.tags?.join('\u0000')) {
      return false;
    }
    for (final key in first.fields.keys) {
      if (first.fields[key]?.text != second.fields[key]?.text) return false;
    }
    return true;
  }

  Future<void> _ensureDiskUnchanged(String path) async {
    final expected = _diskDigest;
    if (expected == null || !await File(path).exists()) {
      throw const VaultExternalModificationException();
    }
    final current = await File(path).readAsBytes();
    if (sha256.convert(current).toString() != expected) {
      throw const VaultExternalModificationException();
    }
    if (Platform.isAndroid) {
      try {
        if (!await FileDialogs.externalVaultMatches(path, expected)) {
          throw const VaultExternalModificationException();
        }
      } on VaultExternalModificationException {
        rethrow;
      } on Object {
        throw const VaultExternalModificationException();
      }
    }
  }

  bool _isInRecycleBin(KdbxDatabase database, KdbxEntry entry) =>
      database.recycleBin?.allEntries.contains(entry) ?? false;

  Future<void> _writeDatabase(
    KdbxDatabase database,
    String path, {
    String? expectedDigest,
  }) async {
    final destination = File(path);
    await destination.parent.create(recursive: true);

    // Preserve the last saved encrypted version before every update.
    if (await destination.exists()) {
      final originalBytes = await destination.readAsBytes();
      if (expectedDigest != null &&
          sha256.convert(originalBytes).toString() != expectedDigest) {
        throw const VaultExternalModificationException();
      }
      final backupPath =
          '${destination.path}.backup-${DateTime.now().microsecondsSinceEpoch}.kdbx';
      await File(backupPath).writeAsBytes(originalBytes, flush: true);
      await _restrictFilePermissions(backupPath);
      await _pruneBackups(destination);
    } else if (expectedDigest != null) {
      throw const VaultExternalModificationException();
    }

    final temporary = File(
      '${destination.path}.tmp-${DateTime.now().microsecondsSinceEpoch}',
    );
    try {
      final bytes = await database.save();
      await temporary.writeAsBytes(bytes, flush: true);
      await _restrictFilePermissions(temporary.path);
      if (expectedDigest != null) await _ensureDiskUnchanged(path);
      // The temp file is next to the vault, so rename stays on the same volume.
      await temporary.rename(destination.path);
      _diskDigest = sha256.convert(bytes).toString();
      if (Platform.isAndroid) {
        try {
          await FileDialogs.commitVaultFile(path);
        } on Object {
          throw const VaultExportException();
        }
      }
    } on Object catch (error) {
      if (await temporary.exists()) {
        try {
          await temporary.delete();
        } on Object {
          // The original vault remains untouched; don't expose file details.
        }
      }
      if (error is VaultExternalModificationException) rethrow;
      if (error is VaultExportException) rethrow;
      throw const VaultSaveException();
    }
  }

  /// Conserva solo las [keep] copias de seguridad más recientes junto a la bóveda.
  Future<void> _pruneBackups(File destination, {int keep = 10}) async {
    final prefix = '${destination.path}.backup-';
    final backups = <File>[];
    await for (final entity in destination.parent.list()) {
      if (entity is File && entity.path.startsWith(prefix)) backups.add(entity);
    }
    backups.sort((a, b) => b.path.compareTo(a.path));
    for (final old in backups.skip(keep)) {
      try {
        await old.delete();
      } on FileSystemException {
        // Si una copia vieja no se puede borrar, se deja y se sigue.
      }
    }
  }

  Future<void> _restrictFilePermissions(String path) async {
    if (!Platform.isLinux && !Platform.isMacOS) return;
    final result = await Process.run('/bin/chmod', ['600', path]);
    if (result.exitCode != 0) throw const VaultSaveException();
  }
}

class VaultUnavailableException implements Exception {
  const VaultUnavailableException();
}

class VaultSaveException implements Exception {
  const VaultSaveException();
}

class VaultExternalModificationException implements Exception {
  const VaultExternalModificationException();
}

class VaultConflictMismatchException implements Exception {
  const VaultConflictMismatchException();
}

class VaultExportException implements Exception {
  const VaultExportException();
}

enum ConflictEntryChangeKind {
  incoming,
  remoteNewer,
  localNewer,
  sameTimeConflict,
  remoteDeletion,
  restoredAfterLocalDelete,
  localDeletionWins,
}

class ConflictEntryChange {
  const ConflictEntryChange({
    required this.title,
    required this.kind,
    required this.localModified,
    required this.remoteModified,
  });

  final String title;
  final ConflictEntryChangeKind kind;
  final DateTime? localModified;
  final DateTime? remoteModified;
}

class ConflictMergePreview {
  const ConflictMergePreview({
    required this.conflictPath,
    required this.changes,
    required this.remoteDeletions,
  });

  final String conflictPath;
  final List<ConflictEntryChange> changes;
  final int remoteDeletions;

  int get incomingCount => changes
      .where((change) => change.kind == ConflictEntryChangeKind.incoming)
      .length;
  int get remoteNewerCount => changes
      .where((change) => change.kind == ConflictEntryChangeKind.remoteNewer)
      .length;
  int get localNewerCount => changes
      .where((change) => change.kind == ConflictEntryChangeKind.localNewer)
      .length;
  int get sameTimeCount => changes
      .where(
          (change) => change.kind == ConflictEntryChangeKind.sameTimeConflict)
      .length;
  int get restoredAfterLocalDeleteCount => changes
      .where((change) =>
          change.kind == ConflictEntryChangeKind.restoredAfterLocalDelete)
      .length;
  int get localDeletionWinsCount => changes
      .where(
          (change) => change.kind == ConflictEntryChangeKind.localDeletionWins)
      .length;
}

class ConflictMergeResult {
  const ConflictMergeResult({required this.archivedConflictCopy});

  final bool archivedConflictCopy;
}
