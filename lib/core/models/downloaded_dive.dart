/// Dive downloaded from the computer (parsed by libdivecomputer, via JSON).
library;

class DiveSample {
  final int timeMs;
  final double depth;
  final double? temp;
  final int? ndl; // no-deco min
  final int? tts; // min to surface (in deco)
  final double ceiling; // deco ceiling (m), 0 if none
  final int? gasIndex; // active mix (index), null if unknown
  final double? ppo2; // bar
  final double? cns; // %
  final double? pressure; // cylinder pressure (bar), AI
  final int? rbt; // remaining bottom time (min), AI
  const DiveSample(this.timeMs, this.depth, this.temp,
      {this.ndl,
      this.tts,
      this.ceiling = 0,
      this.gasIndex,
      this.ppo2,
      this.cns,
      this.pressure,
      this.rbt});
}

class GasMix {
  final double o2; // fraction 0-1
  final double he;
  const GasMix(this.o2, this.he);
}

class DownloadedDive {
  final String fingerprint;
  final DateTime? datetime;
  final int? divetimeSec;
  final double? maxDepth;
  final double? avgDepth;
  final double? tempMin;
  final List<GasMix> gasmixes;
  final List<DiveSample> samples;

  const DownloadedDive({
    required this.fingerprint,
    this.datetime,
    this.divetimeSec,
    this.maxDepth,
    this.avgDepth,
    this.tempMin,
    this.gasmixes = const [],
    this.samples = const [],
  });

  Map<String, dynamic> toJson() => {
        'fingerprint': fingerprint,
        'datetime': datetime?.toIso8601String(),
        'divetime': divetimeSec,
        'maxdepth': maxDepth,
        'avgdepth': avgDepth,
        'tempmin': tempMin,
        'gasmixes': [for (final g in gasmixes) {'o2': g.o2, 'he': g.he}],
        'samples': [
          for (final s in samples)
            [s.timeMs, s.depth, s.temp, s.ndl, s.tts, s.ceiling, s.gasIndex,
              s.ppo2, s.cns, s.pressure, s.rbt],
        ],
      };

  factory DownloadedDive.fromJson(Map<String, dynamic> j) => DownloadedDive(
        fingerprint: j['fingerprint'] as String? ?? '',
        datetime: DateTime.tryParse(j['datetime'] as String? ?? ''),
        divetimeSec: _int(j['divetime']),
        maxDepth: _double(j['maxdepth']),
        avgDepth: _double(j['avgdepth']),
        tempMin: _double(j['tempmin']),
        gasmixes: [
          for (final g in j['gasmixes'] as List<dynamic>? ?? const [])
            _gasMix(g as Map<String, dynamic>),
        ],
        samples: [
          for (final s in j['samples'] as List<dynamic>? ?? const [])
            _sample(s as List<dynamic>),
        ],
      );

  static GasMix _gasMix(Map<String, dynamic> g) =>
      GasMix(_double(g['o2'])!, _double(g['he'])!);

  /// A sample in the order [toJson] writes it. Those kept by older versions of
  /// the app are shorter.
  static DiveSample _sample(List<dynamic> s) {
    Object? at(int i) => i < s.length ? s[i] : null;
    return DiveSample(
      _int(at(0))!,
      _double(at(1))!,
      _double(at(2)),
      ndl: _int(at(3)),
      tts: _int(at(4)),
      ceiling: _double(at(5)) ?? 0,
      gasIndex: _int(at(6)),
      ppo2: _double(at(7)),
      cns: _double(at(8)),
      pressure: _double(at(9)),
      rbt: _int(at(10)),
    );
  }

  static int? _int(Object? v) => (v as num?)?.toInt();
  static double? _double(Object? v) => (v as num?)?.toDouble();
}
