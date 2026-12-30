/// Sampled profile of a dive (depth and, if present, temperature).
library;

class DiveProfile {
  final int intervalSeconds;
  final List<double> timesMinutes;
  final List<double> depths; // metres
  final List<double?> temps; // °C, null where there is no sample
  final List<double> ceiling; // deco ceiling (m), 0 if none (aligned)
  final List<int?> ndl; // no-deco min (null in deco)
  final List<int?> tts; // min to surface (null out of deco)
  final List<double?> ppo2; // bar
  final List<double?> cns; // %
  final List<double?> pressure; // cylinder pressure (bar)
  final List<int?> rbt; // min

  /// The series may be left out if the dive has none; those given have a value
  /// per sample, like [depths].
  DiveProfile({
    required this.intervalSeconds,
    required this.timesMinutes,
    required this.depths,
    List<double?>? temps,
    List<double>? ceiling,
    List<int?>? ndl,
    List<int?>? tts,
    List<double?>? ppo2,
    List<double?>? cns,
    List<double?>? pressure,
    List<int?>? rbt,
  })  : temps = temps ?? _none(depths),
        ceiling = ceiling ?? List.filled(depths.length, 0),
        ndl = ndl ?? _none(depths),
        tts = tts ?? _none(depths),
        ppo2 = ppo2 ?? _none(depths),
        cns = cns ?? _none(depths),
        pressure = pressure ?? _none(depths),
        rbt = rbt ?? _none(depths) {
    for (final series in [
      timesMinutes, this.temps, this.ceiling, this.ndl, this.tts, //
      this.ppo2, this.cns, this.pressure, this.rbt,
    ]) {
      if (series.length != depths.length) {
        throw ArgumentError(
            '${series.length} values for ${depths.length} samples');
      }
    }
  }

  static List<T?> _none<T>(List<double> depths) =>
      List.filled(depths.length, null);

  bool get hasTemp => temps.any((t) => t != null);
  bool get hasDeco => ceiling.any((c) => c > 0);
  bool get isEmpty => depths.isEmpty;
}
