/// Pure (testable) utilities for Drive backup names/pruning.
library;

/// Backups are uploaded gzip-compressed (12 MB -> <1 MB), all named
/// `PanDive-…`.
const backupPrefix = 'PanDive-';
const latestBackupName = '${backupPrefix}latest.ddb.gz';
const documentsBackupName = '${backupPrefix}documents-latest.zip';

String _p2(int v) => v.toString().padLeft(2, '0');

/// Name with local timestamp: PanDive-YYYYMMDD-HHMMSS.ddb.gz
String backupFileName(DateTime t) =>
    '$backupPrefix${t.year}${_p2(t.month)}${_p2(t.day)}-'
    '${_p2(t.hour)}${_p2(t.minute)}${_p2(t.second)}.ddb.gz';

/// Would restoring a backup with stamp [backup] overwrite data newer than the
/// local one ([local])? Without a local stamp we can't tell: no warning. Backup without a stamp
/// (older than the feature) and local with a stamp: almost certainly older, warn.
bool restoreWouldLoseData(DateTime? local, DateTime? backup) =>
    local != null && (backup == null || local.isAfter(backup));

final _timestamped = RegExp(r'^PanDive-\d{8}-\d{6}\.ddb\.gz$');

/// Is it a timestamped copy (not the "latest")? Those count towards the
/// [idsToPrune] limit.
bool isTimestampedBackup(String name) => _timestamped.hasMatch(name);

/// Timestamped copies kept on Drive.
const _kept = 10;

/// Given a list of timestamped copies (id + date), returns the ids to
/// delete to keep only the most recent.
List<String> idsToPrune(List<(String id, DateTime when)> items) {
  final sorted = [...items]..sort((a, b) => b.$2.compareTo(a.$2));
  return [for (var i = _kept; i < sorted.length; i++) sorted[i].$1];
}
