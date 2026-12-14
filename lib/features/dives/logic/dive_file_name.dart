/// Name of the files exported from a dive.
library;

import 'package:intl/intl.dart';

import 'package:pandive/core/models/models.dart';

/// "pandive_2026-04-15_El_Fitó.pdf".
String diveFileName(Dive dive, String extension) {
  final place = (dive.place ?? '')
      .replaceAll(RegExp(r'[^\p{L}\p{N}-]+', unicode: true), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');
  return '${[
    'pandive',
    if (dive.date != null) DateFormat('yyyy-MM-dd', 'en').format(dive.date!),
    if (place.isNotEmpty) place else '${dive.number ?? dive.id}',
  ].join('_')}.$extension';
}
