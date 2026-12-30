part of 'drive_backup.dart';

/// Shared sync file (in the backups folder; its
/// name doesn't match the timestamped backups, so it isn't pruned). It's
/// gzip-compressed: a 12 MB DB becomes <1 MB (mobile data).
const syncFileName = 'sync-logbook.ddb.gz';
const _presencePrefix = 'presence-';

/// State of the sync file on Drive.
class RemoteSync {
  final String? id; // null = doesn't exist yet
  final String? md5;
  final DateTime? modified;
  const RemoteSync(this.id, this.md5, [this.modified]);
  bool get exists => id != null;
}

/// Another device with Pandive open recently.
class DevicePresence {
  final String device;
  final DateTime time;
  const DevicePresence(this.device, this.time);
}

/// Drive operations for [SyncController] (always silent auth).
extension DriveSyncOps on DriveBackupService {
  Future<(drive.DriveApi, String)> _syncApi() async {
    final api = await _api();
    return (api, await _ensureFolder(api));
  }

  /// State of the sync file ([RemoteSync.exists] false if there's none yet).
  Future<RemoteSync> remoteSync() async {
    final (api, folder) = await _syncApi();
    final res = await api.files.list(
      q: "'$folder' in parents and name='$syncFileName' and trashed=false",
      $fields: 'files(id,md5Checksum,modifiedTime)',
    );
    final f = res.files;
    if (f == null || f.isEmpty) return const RemoteSync(null, null);
    return RemoteSync(f.first.id, f.first.md5Checksum, f.first.modifiedTime);
  }

  /// Uploads [raw] (the uncompressed DB) as the sync file; returns its new
  /// state.
  Future<RemoteSync> uploadSync(List<int> raw, RemoteSync remote) async {
    final (api, folder) = await _syncApi();
    final bytes = GZipEncoder().encodeBytes(raw);
    final media = drive.Media(Stream.value(bytes), bytes.length);
    final f = remote.exists
        ? await api.files.update(drive.File(), remote.id!,
            uploadMedia: media, $fields: 'id,md5Checksum')
        : await api.files.create(
            drive.File()
              ..name = syncFileName
              ..parents = [folder],
            uploadMedia: media,
            $fields: 'id,md5Checksum');
    return RemoteSync(
        f.id, f.md5Checksum ?? (throw StateError('upload without md5')));
  }

  /// Content (uncompressed) of the sync file [remote], which must exist.
  Future<List<int>> downloadSync(RemoteSync remote) async {
    final (api, _) = await _syncApi();
    return GZipDecoder().decodeBytes(await _download(api, remote.id!));
  }

  /// Saves the version discarded in a divergence as a timestamped
  /// backup (shows up in Restore).
  Future<void> uploadDiscarded(List<int> bytes) async {
    final (api, folder) = await _syncApi();
    await _upload(api, folder, backupFileName(DateTime.now()), GZipEncoder().encodeBytes(bytes));
    await _prune(api, folder);
  }

  /// Uploads the document images zip if they changed since last time.
  Future<void> syncDocumentsUp(Settings s) async {
    if (isWeb) return; // no documents on web (no files on disk)
    final dir = await documentsDir();
    final parts = <String>[
      await for (final e in dir.list())
        if (e is File) '${e.uri.pathSegments.last}:${await e.length()}',
    ]..sort();
    final sig = parts.join('|');
    if (sig == s.syncDocsSig) return;
    final (api, folder) = await _syncApi();
    await _backupDocuments(api, folder);
    await s.setSyncDocsSig(sig);
  }

  /// Brings the document images from Drive into `documents/`, if there are any.
  Future<void> syncDocumentsDown() async {
    if (isWeb) return;
    final (api, folder) = await _syncApi();
    await _restoreDocuments(api, folder);
  }

  /// Marks this device as active now.
  Future<void> writePresence(String deviceId, String deviceName) async {
    final (api, folder) = await _syncApi();
    final body = utf8.encode(jsonEncode({
      'device': deviceName,
      'time': DateTime.now().toUtc().toIso8601String(),
    }));
    await _upload(api, folder, '$_presencePrefix$deviceId.json', body,
        replace: true);
  }

  /// Presence of the other devices (any age).
  Future<List<DevicePresence>> otherPresence(String deviceId) async {
    final (api, folder) = await _syncApi();
    final res = await api.files.list(
      q: "'$folder' in parents and name contains '$_presencePrefix' "
          'and trashed=false',
      $fields: 'files(id,name)',
    );
    final out = <DevicePresence>[];
    for (final f in res.files ?? const <drive.File>[]) {
      if (f.name == '$_presencePrefix$deviceId.json') continue;
      try {
        final j = jsonDecode(utf8.decode(await _download(api, f.id!)))
            as Map<String, dynamic>;
        final t = DateTime.tryParse(j['time'] as String? ?? '');
        if (t != null) out.add(DevicePresence(j['device'] as String? ?? '?', t));
      } on FormatException {
        continue; // half-written or foreign file: not a device
      }
    }
    return out;
  }
}
