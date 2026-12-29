/// Personal logbook records: the dive that set each mark.
library;

class DiveRecord {
  final int diveId;
  final double value;
  final DateTime? date;
  final String? site;
  const DiveRecord(this.diveId, this.value, this.date, this.site);
}

class PersonalRecords {
  final DiveRecord? deepest; // m
  final DiveRecord? longest; // min
  final DiveRecord? coldest; // °C
  final DiveRecord? highestTts; // min to surface
  final DiveRecord? longestCeiling; // longest time under a ceiling (min)
  const PersonalRecords({
    this.deepest,
    this.longest,
    this.coldest,
    this.highestTts,
    this.longestCeiling,
  });

  bool get isEmpty =>
      deepest == null &&
      longest == null &&
      coldest == null &&
      highestTts == null &&
      longestCeiling == null;
}
