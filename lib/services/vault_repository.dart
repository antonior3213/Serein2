import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:tom_kpasslib/tom_kpasslib.dart';

import 'file_dialogs.dart';

class VaultRepository {
  KdbxDatabase? _database;
  String? _path;
  String? _diskDigest;
  int _generation = 0;
  Future<void> _pending = Future.value();
  bool _exportPending = false;

  bool get isOpen => _database != null;

  String? get path => _path;
  bool get exportPending => _exportPending;

  Future<T> _run<T>(Future<T> Function(int generation) operation) {
    final generation = _generation;
    final result = _pending.then((_) {
      _checkSession(generation);
      return operation(generation);
    });
    _pending = result.then<void>((_) {}, onError: (Object error, StackTrace stack) {});
    return result;
  }

  void _checkSession(int generation) {
    if (_generation != generation) throw const VaultUnavailableException();
  }

  Future<void> verifyMasterPassword(
    String password, {
    bool verifyExternalDocument = false,
  }) async {
    final generation = _generation;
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
    _checkSession(generation);
    if (candidate.root.uuid != database.root.uuid) {
      throw const VaultUnavailableException();
    }
  }

  List<KdbxEntry> get entries {
    final database = _requireDatabase();
    final deleted = database.recycleBin?.allEntries.toSet() ?? {};
    return database.root.allEntries
        .where((entry) => !deleted.contains(entry))
        .toList(growable: false);
  }

  List<KdbxEntry> get deletedEntries {
    return _requireDatabase().recycleBin?.allEntries.toList(growable: false) ??
        const <KdbxEntry>[];
  }

  String field(KdbxEntry entry, String name) {
    if (name == 'Tags') {
      // Older versions of Serein stored tags in a custom string field.
      final legacy = entry.fields['Tags']?.text ?? '';
      return {...?entry.tags, ..._parseTags(legacy)}.join(', ');
    }
    return entry.fields[name]?.text ?? '';
  }

  static Iterable<String> _parseTags(String text) =>
      text.split(RegExp('[,;]')).map((tag) => tag.trim()).where((tag) => tag.isNotEmpty);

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
    final generation = _generation;
    final local = _requireDatabase();
    final localDigest = _diskDigest!;
    final localPath = _path;
    if (localPath == null) throw const VaultUnavailableException();
    await _ensureDiskUnchanged(localPath);
    final remoteBytes = await File(conflictPath).readAsBytes();
    final remote = await _openDatabase(remoteBytes, password);
    _checkSession(generation);
    _checkSameVault(local, remote);
    return _buildPreview(local, remote, conflictPath, localDigest,
        sha256.convert(remoteBytes).toString());
  }

  Future<ConflictMergeResult> mergeConflict({
    required ConflictMergePreview preview,
    required String password,
  }) => _run((generation) async {
    final conflictPath = preview.conflictPath;
    final localPath = _path;
    final localDigest = _diskDigest;
    if (localPath == null || localDigest == null) {
      throw const VaultUnavailableException();
    }
    final localBytes = await File(localPath).readAsBytes();
    if (localDigest != preview.localDigest ||
        sha256.convert(localBytes).toString() != localDigest) {
      throw const VaultExternalModificationException();
    }
    final remoteBytes = await File(conflictPath).readAsBytes();
    final remoteDigest = sha256.convert(remoteBytes).toString();
    if (remoteDigest != preview.remoteDigest) {
      throw const VaultExternalModificationException();
    }
    final local = await _openDatabase(localBytes, password);
    final remote = await _openDatabase(remoteBytes, password);
    _checkSameVault(local, remote);

    // Resolve tombstones by timestamp. The KDBX library otherwise treats every
    // deletion as final, even when the other copy contains a newer edit.
    _applyTombstoneRecency(local, remote);
    // Work on a fresh copy: a failed write must not alter the open in-memory DB.
    local.merge(remote);
    await _writeDatabase(local, await _encode(local), localPath, generation,
        expectedDigest: localDigest);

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
  });

  bool isFavorite(KdbxEntry entry) => field(entry, 'Favorite') == 'true';

  bool isDeleted(KdbxEntry entry) {
    final database = _requireDatabase();
    return _isInRecycleBin(database, entry);
  }

  Future<void> create({required String path, required String password}) => _run((generation) async {
    if (password.length < 12) throw ArgumentError('Usa al menos 12 caracteres.');
    if (await File(path).exists()) throw const VaultAlreadyExistsException();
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

    await _writeDatabase(database, await _encode(database), path, generation);
  });

  Future<void> open({required String path, required String password}) => _run((generation) async {
    try {
      final pending = Platform.isAndroid && await FileDialogs.prepareVault(path);
      final fileBytes = await File(path).readAsBytes();
      final database = await _openDatabase(fileBytes, password);
      _checkSession(generation);
      _database = database;
      _path = path;
      _diskDigest = sha256.convert(fileBytes).toString();
      _exportPending = pending;
      if (Platform.isAndroid) await FileDialogs.rememberOpened(path);
    } on Object {
      throw const VaultUnavailableException();
    }
  });

  Future<void> save() => _edit<void>((_) {});

  Future<void> retryExternalExport() => _run((generation) async {
    final path = _path;
    if (!Platform.isAndroid || path == null) {
      throw const VaultUnavailableException();
    }
    await FileDialogs.commitVaultFile(path);
    _checkSession(generation);
    _exportPending = false;
  });

  Future<KdbxEntry> putEntry({
    KdbxEntry? existing,
    required String title,
    required String username,
    required String password,
    required String url,
    required String notes,
    required String tags,
    required bool favorite,
  }) {
    final id = existing?.uuid;
    return _edit((database) {
    final entry = id == null ? database.createEntry(parent: database.root) :
        _findEntry(database, id, deleted: false);
    if (id != null) entry.pushHistory();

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
      'Favorite': KdbxTextField.fromText(text: favorite.toString()),
    });
    entry.fields.remove('Tags');
    entry.tags = _parseTags(tags).toSet().toList();
    entry.times.touch();
    return entry;
    });
  }

  Future<void> moveToRecycleBin(KdbxEntry entry) {
    final id = entry.uuid;
    return _edit((database) {
      final current = _findEntry(database, id, deleted: false);
      database.meta.recycleBinEnabled = true;
      database.move(item: current, target: database.recycleBin!);
    });
  }

  Future<KdbxEntry> restore(KdbxEntry entry) {
    final id = entry.uuid;
    return _edit((database) {
      final current = _findEntry(database, id, deleted: true);
      final previous = database.getGroup(uuid: current.previousParent);
      final bin = database.recycleBin!;
      final target = previous == null || previous == bin || bin.allGroups.contains(previous)
          ? database.root : previous;
      database.move(item: current, target: target);
      return current;
    });
  }

  Future<void> permanentlyDelete(KdbxEntry entry) {
    final id = entry.uuid;
    return _edit((database) =>
        database.move(item: _findEntry(database, id, deleted: true), target: null));
  }

  static KdbxEntry _findEntry(KdbxDatabase db, KdbxUuid id, {required bool deleted}) {
    final entry = db.root.allEntries.firstWhere((e) => e.uuid == id,
        orElse: () => throw const VaultUnavailableException());
    if ((db.recycleBin?.allEntries.contains(entry) ?? false) != deleted) {
      throw const VaultUnavailableException();
    }
    return entry;
  }

  Future<T> _edit<T>(T Function(KdbxDatabase) change) => _run((generation) async {
    final database = _requireDatabase();
    final path = _path!;
    final digest = _diskDigest!;
    if (_exportPending) throw const VaultExportException();
    await _ensureDiskUnchanged(path);
    // The isolate owns a copy. Publish it only after the encrypted file commits.
    final (candidate, bytes, result) = await _stage(database, change);
    await _writeDatabase(candidate, bytes, path, generation, expectedDigest: digest);
    return result;
  });

  static Future<(KdbxDatabase, List<int>, T)> _stage<T>(
      KdbxDatabase database, T Function(KdbxDatabase) change) => Isolate.run(() async {
    final result = change(database);
    return (database, await database.save(), result);
  });

  static Future<List<int>> _encode(KdbxDatabase db) => Isolate.run(db.save);

  void close() {
    _generation++;
    _exportPending = false;
    _database = null;
    _path = null;
    _diskDigest = null;
  }

  KdbxDatabase _requireDatabase() {
    final database = _database;
    if (database == null) throw const VaultUnavailableException();
    return database;
  }

  static Future<KdbxDatabase> _openDatabase(List<int> bytes, String password) async {
    try {
      return await Isolate.run(() => KdbxDatabase.fromBytes(
        data: bytes,
        credentials: KdbxCredentials(
          password: ProtectedData.fromString(password),
        ),
      ));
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
    String localDigest,
    String remoteDigest,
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
      localDigest: localDigest,
      remoteDigest: remoteDigest,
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
    List<int> bytes,
    String path,
    int generation, {
    String? expectedDigest,
  }) async {
    final destination = File(path).absolute;
    _checkSession(generation);
    await destination.parent.create(recursive: true);
    final temporary = File(
      '${destination.path}.tmp-${DateTime.now().microsecondsSinceEpoch}',
    );
    try {
      await temporary.create(exclusive: true);
      await _restrictFilePermissions(temporary.path);
      await temporary.writeAsBytes(bytes, flush: true);
      if (expectedDigest != null) {
        await _ensureDiskUnchanged(path);
        final original = await destination.readAsBytes();
        if (sha256.convert(original).toString() != expectedDigest) {
          throw const VaultExternalModificationException();
        }
        final backup = File('${destination.path}.backup-${DateTime.now().microsecondsSinceEpoch}.kdbx');
        await backup.create(exclusive: true);
        await _restrictFilePermissions(backup.path);
        await backup.writeAsBytes(original, flush: true);
        await _ensureDiskUnchanged(path);
      } else {
        _checkSession(generation);
        try {
          await destination.create(exclusive: true);
        } on FileSystemException {
          if (await destination.exists()) throw const VaultAlreadyExistsException();
          rethrow;
        }
      }
      _checkSession(generation);
      await temporary.rename(destination.path);
      if (generation == _generation) {
        _database = database;
        _path = path;
        _diskDigest = sha256.convert(bytes).toString();
        _exportPending = Platform.isAndroid;
      }
      if (Platform.isAndroid) {
        try {
          await FileDialogs.commitVaultFile(path);
          if (generation == _generation) _exportPending = false;
        } on Object {
          throw const VaultExportException();
        }
        if (expectedDigest == null && generation == _generation) {
          await FileDialogs.rememberOpened(path);
        }
      }
      if (expectedDigest != null) await _pruneBackups(destination);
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
      if (error is VaultAlreadyExistsException) rethrow;
      if (error is VaultUnavailableException) rethrow;
      throw const VaultSaveException();
    }
  }

  /// Conserva solo las [keep] copias de seguridad más recientes junto a la bóveda.
  Future<void> _pruneBackups(File destination, {int keep = 10}) async {
    final name = RegExp.escape(destination.uri.pathSegments.last);
    final pattern = RegExp('^$name\\.backup-([0-9]+)\\.kdbx\$');
    final backups = <File>[];
    try {
      await for (final entity in destination.parent.list(followLinks: false)) {
        if (entity is File && pattern.hasMatch(entity.uri.pathSegments.last)) backups.add(entity);
      }
    } on FileSystemException {
      return;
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

class VaultAlreadyExistsException implements Exception {
  const VaultAlreadyExistsException();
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
    required this.localDigest,
    required this.remoteDigest,
    required this.changes,
    required this.remoteDeletions,
  });

  final String conflictPath;
  final String localDigest;
  final String remoteDigest;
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
