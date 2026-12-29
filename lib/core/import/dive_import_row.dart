/// A dive of a file about to be imported, as the review list shows it.
library;

class DiveImportRow {
  final int key; // identifies it in its file
  final DateTime when;
  final String? place;
  final String? country;
  final double? minutes;
  final double? maxDepth;

  /// Already in the logbook (same date and time): it isn't imported.
  final bool duplicate;

  const DiveImportRow({
    required this.key,
    required this.when,
    this.place,
    this.country,
    this.minutes,
    this.maxDepth,
    this.duplicate = false,
  });
}
