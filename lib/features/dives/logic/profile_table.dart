/// Every sample of a dive profile as a table: time since the start of the dive
/// plus whatever was recorded. Used by the PDF and the CSV export.
library;

import 'package:intl/intl.dart';

import 'package:pandive/core/models/models.dart';
import 'package:pandive/l10n/app_localizations.dart';

class ProfileColumn {
  final String header;
  final int decimals;
  final List<Object?> values; // num, String, or null where there is no data
  const ProfileColumn(this.header, this.values, [this.decimals = 0]);

  /// Sample [i] as text, empty without data.
  String text(int i) {
    final v = i < values.length ? values[i] : null;
    return v is num ? v.toStringAsFixed(decimals) : (v as String? ?? '');
  }
}

class ProfileTable {
  final String timeLabel;
  final List<int> seconds; // since the start of the dive
  final List<ProfileColumn> columns; // only those with some data
  const ProfileTable(this.timeLabel, this.seconds, this.columns);

  int get length => seconds.length;

  /// [gasPerSample]: cylinder index in use at each sample, if known.
  factory ProfileTable.of(DiveProfile p, List<int?>? gasPerSample,
      List<Cylinder> cyls, AppLocalizations t) {
    String? gas(int? i) => i == null
        ? null
        : (i >= 0 && i < cyls.length)
            ? cyls[i].gasLabel(t.gasAir)
            : '${t.gas} ${i + 1}';
    final all = [
      ProfileColumn('${t.sampleDepth} (m)', p.depths, 1),
      ProfileColumn('${t.sampleTemp} (°C)', p.temps, 1),
      ProfileColumn('NDL (min)', p.ndl),
      if (p.hasDeco) ProfileColumn('${t.sampleCeiling} (m)', p.ceiling),
      ProfileColumn('TTS (min)', p.tts),
      ProfileColumn('ppO2 (bar)', p.ppo2, 2),
      ProfileColumn('CNS (%)', p.cns),
      ProfileColumn('${t.samplePressure} (bar)', p.pressure),
      ProfileColumn('RBT (min)', p.rbt),
      ProfileColumn(t.gas, [for (final g in gasPerSample ?? <int?>[]) gas(g)]),
    ];
    return ProfileTable(
      t.sampleTime,
      [for (var i = 0; i < p.depths.length; i++) i * p.intervalSeconds],
      [for (final c in all) if (c.values.any((v) => v != null)) c],
    );
  }

  /// CSV the spreadsheet of [locale] opens as is: where the decimal separator
  /// is a comma, columns are split with ";" (as Excel does).
  String toCsv(String locale) {
    final comma =
        NumberFormat.decimalPattern(locale).symbols.DECIMAL_SEP == ',';
    final sep = comma ? ';' : ',';
    String quote(String s) => s.contains(RegExp('["\r\n$sep]'))
        ? '"${s.replaceAll('"', '""')}"'
        : s;
    String cell(ProfileColumn c, int i) {
      final s = c.text(i);
      final number = i < c.values.length && c.values[i] is num;
      return number && comma ? s.replaceFirst('.', ',') : quote(s);
    }

    final lines = [
      [
        quote(timeLabel),
        quote('$timeLabel (s)'),
        for (final c in columns) quote(c.header),
      ].join(sep),
      for (var i = 0; i < length; i++)
        [
          hourMinSec(seconds[i]),
          '${seconds[i]}',
          for (final c in columns) cell(c, i),
        ].join(sep),
    ];
    return '${lines.join('\r\n')}\r\n';
  }
}

String _two(int v) => v.toString().padLeft(2, '0');

/// "75:10".
String minSec(int s) => '${s ~/ 60}:${_two(s % 60)}';

/// "1:15:10": with the hours, so spreadsheets don't read minutes as hours.
String hourMinSec(int s) =>
    '${s ~/ 3600}:${_two(s % 3600 ~/ 60)}:${_two(s % 60)}';
