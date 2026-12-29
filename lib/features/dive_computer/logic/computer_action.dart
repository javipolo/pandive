/// What to ask a dive computer for.
library;

enum ComputerAction {
  /// The dives since the last download.
  downloadNew,

  /// The N most recent ones, downloaded before or not.
  recheckRecent,

  /// Every dive in its memory.
  downloadAll,

  /// Nothing: its most recent dive is where the next download will start.
  markImported;

  /// Stops at the last dive downloaded? The others read past it.
  bool get stopsAtLastDownload => this == downloadNew;
}
