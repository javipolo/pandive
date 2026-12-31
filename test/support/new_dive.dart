import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/models/models.dart';

/// Adds a dive with the given data. Place and buddies go as raw columns, so a
/// test can also make rows the editor wouldn't (text without its ID).
int newDive(
  DivemateDb db,
  DateTime when, {
  int? number,
  double? maxDepth,
  double? avgDepth,
  double? durationMin,
  double? waterTemp,
  double? airTemp,
  double? weight,
  String? suit,
  String? undersuit,
  String? diveType,
  String? surfaceInterval,
  int rating = 0,
  String? comments,
  String? place,
  String? country,
  int? placeId,
  String? buddy,
  String? buddyIds,
}) {
  final id = db.createDive(
    DiveDraft(
      when: when,
      maxDepth: maxDepth,
      avgDepth: avgDepth,
      durationMin: durationMin,
      waterTemp: waterTemp,
      airTemp: airTemp,
      gear: DiveGear(weight: weight, suit: suit, undersuit: undersuit),
      diveType: diveType,
      surfaceInterval: surfaceInterval,
      rating: rating,
      comments: comments,
    ),
    number: number,
  );
  db.updateDive(id, {
    'Place': ?place,
    'Country': ?country,
    'PlaceID': ?placeId,
    'Buddy': ?buddy,
    'BuddyIDs': ?buddyIds,
  });
  return id;
}
