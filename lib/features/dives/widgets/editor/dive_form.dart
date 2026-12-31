/// Scalar fields of a dive (date, depths, times, etc.).
/// Site, buddies and cylinders are handled separately with pickers.
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/models/models.dart';
import 'package:pandive/core/text/decimal.dart';
import 'package:pandive/features/dives/widgets/editor/date_time_field.dart';
import 'package:pandive/core/widgets/labeled_field.dart';
import 'package:pandive/core/widgets/suggest_field.dart';
import 'package:pandive/features/dives/widgets/editor/star_rating.dart';
import 'package:pandive/l10n/app_localizations.dart';

/// Controllers of the scalar text fields.
class DiveFormControllers {
  final maxDepth = TextEditingController();
  final avgDepth = TextEditingController();
  final duration = TextEditingController();
  final waterTemp = TextEditingController();
  final airTemp = TextEditingController();
  final weight = TextEditingController();
  final suit = TextEditingController();
  final undersuit = TextEditingController();
  final surfaceInterval = TextEditingController();
  final comments = TextEditingController();

  /// With the values of [d], or empty.
  DiveFormControllers(Dive? d) {
    if (d == null) return;
    String n(double? v) => v == null ? '' : '$v';
    maxDepth.text = n(d.maxDepth);
    avgDepth.text = n(d.avgDepth);
    duration.text = d.durationMin == null ? '' : '${d.durationMin!.round()}';
    waterTemp.text = n(d.waterTemp);
    airTemp.text = n(d.airTemp);
    gear = DiveGear(
        weight: d.weight, suit: d.suit, undersuit: d.undersuit);
    surfaceInterval.text = d.surfaceInterval ?? '';
    comments.text = d.comments ?? '';
  }

  DiveGear get gear => DiveGear(
      weight: weight.number,
      suit: suit.textOrNull,
      undersuit: undersuit.textOrNull);
  set gear(DiveGear g) {
    weight.text = g.weight == null ? '' : '${g.weight}';
    suit.text = g.suit ?? '';
    undersuit.text = g.undersuit ?? '';
  }

  void dispose() {
    for (final c in [
      maxDepth, avgDepth, duration, waterTemp, airTemp, weight,
      suit, undersuit, surfaceInterval, comments,
    ]) {
      c.dispose();
    }
  }
}

/// What the user typed in a field.
extension FieldValue on TextEditingController {
  double? get number => parseDecimal(text);
  String? get textOrNull => text.trim().isEmpty ? null : text.trim();
}

/// (Embeddable) Column with the scalar fields.
class DiveForm extends StatelessWidget {
  final DiveFormControllers c;
  final DateTime when;
  final ValueChanged<DateTime> onWhen;
  final int rating;
  final ValueChanged<int> onRating;
  final List<String> suits, undersuits; // used before, to pick from

  const DiveForm({
    super.key,
    required this.c,
    required this.when,
    required this.onWhen,
    required this.rating,
    required this.onRating,
    this.suits = const [],
    this.undersuits = const [],
  });

  Widget _two(Widget a, Widget b) => Row(children: [
        Expanded(child: a),
        const SizedBox(width: 12),
        Expanded(child: b),
      ]);

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DateTimeField(value: when, onChanged: onWhen),
        StarRating(value: rating, label: t.ratingLabel, onChanged: onRating),
        _two(
          LabeledField(controller: c.maxDepth, label: t.fieldMaxDepthM, number: true),
          LabeledField(controller: c.avgDepth, label: t.fieldAvgDepthM, number: true),
        ),
        _two(
          LabeledField(controller: c.duration, label: t.fieldDurationMin, number: true),
          LabeledField(controller: c.weight, label: t.fieldWeightKg, number: true),
        ),
        _two(
          LabeledField(controller: c.waterTemp, label: t.fieldWaterTempC, number: true),
          LabeledField(controller: c.airTemp, label: t.fieldAirTempC, number: true),
        ),
        _two(
          SuggestField(controller: c.suit, label: t.fieldSuit, options: suits),
          SuggestField(
              controller: c.undersuit,
              label: t.fieldUndersuit,
              options: undersuits),
        ),
        LabeledField(controller: c.surfaceInterval, label: t.fieldSurfaceInt),
        LabeledField(controller: c.comments, label: t.fieldNotes, maxLines: 4),
      ],
    );
  }
}
