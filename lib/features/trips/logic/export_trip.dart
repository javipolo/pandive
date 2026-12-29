/// Exports trips as .ddb: their dives (data, site with coordinates, buddies,
/// cylinders, tags, computer and, optionally, the profile), the trip itself
/// and the trip buddies. One trip is named "Year-Trip name-PanDive.ddb".
library;

import 'dart:io';

import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/export/ddb_export.dart';
import 'package:pandive/core/models/models.dart';

/// Generates the .ddb of one or several trips (temp file) to share
/// or save with shareOrSaveFile. null if there are no trips.
Future<File?> buildTripsDdb(DivemateDb source, List<Trip> trips,
    {bool withProfiles = false}) async {
  if (trips.isEmpty) return null;
  return buildTempDdb(tripsFileBase(trips), (out) async {
    for (final trip in trips) {
      await copyTrip(
          from: source, to: out, trip: trip, withProfiles: withProfiles);
    }
  });
}

/// Base file name. One trip: "Year-Trip name-PanDive"; several: their names
/// joined with "_", or "N-trips" if that gets long.
String tripsFileBase(List<Trip> trips) {
  if (trips.length == 1) {
    final trip = trips.single;
    final year = (trip.lastDate ?? trip.firstDate)?.year;
    return [
      if (year != null) '$year',
      if (fileNameSafe(trip.name) case final name when name.isNotEmpty) name,
      'PanDive',
    ].join('-');
  }
  final names = [
    for (final t in trips)
      if (fileNameSafe(t.name) case final name when name.isNotEmpty) name,
  ].join('_');
  final base = names.length <= 50 ? names : '${trips.length}-trips';
  return '$base-PanDive';
}

/// Copies [trip] with its ports, buddies and dives.
Future<void> copyTrip(
    {required DivemateDb from,
    required DivemateDb to,
    required Trip trip,
    bool withProfiles = false}) async {
  final ports = from.tripPorts(trip.id);
  final id = to.inTransaction(() {
    final id = to.createTrip(trip.name);
    to.setTripPorts(id,
        departureId: to.copyPort(ports.departure),
        arrivalId: to.copyPort(ports.arrival));
    to.setTripBuddies(id, [
      for (final b in from.tripBuddies(trip.id)) to.findOrCreateBuddy(b.name),
    ]);
    return id;
  });
  await copyDives(
      from: from,
      to: to,
      dives: from.listDivesByTrip(trip.id),
      withProfiles: withProfiles,
      onCopied: (diveId) => to.assignDivesToTrip(id, [diveId]));
}
