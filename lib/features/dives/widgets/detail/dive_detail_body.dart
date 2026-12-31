/// Body of a dive's detail: compact sections (no./date, site + port,
/// buddy + dive type + tags, profile + surface interval + metrics, gases, deco, cylinders, computer).
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/text/date_formats.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/features/dives/logic/dive_metrics.dart';
import 'package:pandive/features/dives/logic/surface_interval.dart';
import 'package:pandive/features/dives/widgets/detail/cylinder_tile.dart';
import 'package:pandive/core/widgets/dive_detail_fields.dart';
import 'package:pandive/features/dives/widgets/detail/profile_section.dart';
import 'package:pandive/features/tags/widgets/tag_chips.dart';
import 'package:pandive/l10n/app_localizations.dart';

class DiveDetailBody extends StatelessWidget {
  final DivemateDb db;
  final Dive dive;
  final ScrollController? controller;
  const DiveDetailBody(
      {super.key, required this.db, required this.dive, this.controller});

  String? _m(double? v) => v == null ? null : '${v.toStringAsFixed(1)} m';
  String? _c(double? v) => v == null ? null : '${v.toStringAsFixed(1)} °C';

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).languageCode;
    final site = dive.placeId != null ? db.getSite(dive.placeId!) : null;
    final port = db.divePort(dive.id);
    final profile = db.diveProfile(dive.id);
    final cyls = db.diveTanks(dive.id);
    final buddies = db.diveBuddies(dive.id).map((b) => b.name).join(', ');
    final tags = db.diveTags(dive.id);
    final inherited =
        db.inheritedTags(placeId: dive.placeId, diveType: dive.diveType);

    final surfint = surfaceIntervalMinutes(db, dive);
    final metrics = DiveMetrics.of(db, dive, profile, cyls);
    final facts = metrics.facts;

    String? f1(double? v, String u) => v == null ? null : '${v.toStringAsFixed(1)} $u';

    return ListView(
      controller: controller,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        twoCol(
          LabeledValue(t.fieldNumber, dive.number?.toString()),
          LabeledValue(t.fieldDate,
              dive.date == null ? null : dayTimeFormat(locale).format(dive.date!)),
          leftFlex: 1,
          rightFlex: 2,
        ),
        sectionLine(),
        LabeledValue(t.fieldSite, dive.place ?? site?.name),
        twoCol(LabeledValue(t.fieldCountry, dive.country ?? site?.country),
            LabeledValue(t.fieldRegion, site?.region)),
        if (port != null) LabeledValue(t.port, port.name),
        if (site?.notes != null) LabeledValue(t.siteNotes, site!.notes),
        sectionLine(),
        LabeledValue(t.fieldBuddy, buddies),
        LabeledValue(t.diveType, dive.diveType),
        if (tags.isNotEmpty || inherited.isNotEmpty) ...[
          const SizedBox(height: 4),
          TagChips(own: tags, inherited: inherited),
        ],
        sectionLine(),
        if (profile != null && !profile.isEmpty)
          ProfileSection(db: db, dive: dive, profile: profile),
        twoCol(
            LabeledValue(t.fieldSurfaceInt,
                surfint == null ? null : formatInterval(surfint)),
            LabeledValue(t.statDuration,
                dive.durationMin == null ? null : '${dive.durationMin!.round()} min')),
        twoCol(LabeledValue(t.statAvgDepth, _m(facts.avgDepth)),
            LabeledValue(t.statMaxDepth, _m(dive.maxDepth))),
        twoCol(LabeledValue(t.statTempAvg, _c(metrics.avgTemp)),
            LabeledValue(t.statTempMin, _c(facts.minTemp))),
        sectionLine(),
        twoCol(LabeledValue(t.sacBarLabel, f1(metrics.sac, 'bar/min')),
            LabeledValue(t.rmvLabel, f1(metrics.rmv, 'l/min'))),
        twoCol(
            LabeledValue(t.ppo2Max, ff(metrics.maxPpO2)),
            LabeledValue(
                t.ppheMax, ff(metrics.maxPpHe))),
        if (!dive.gear.isEmpty) ...[
          sectionLine(),
          threeCol(
              LabeledValue(t.statWeight, f1(dive.gear.weight, 'kg')),
              LabeledValue(t.fieldSuit, dive.suit),
              LabeledValue(t.fieldUndersuit, dive.undersuit)),
        ],
        if (facts.isDeco) ...[
          sectionLine(),
          twoCol(
              LabeledValue(t.decoLabel, t.decoYes),
              LabeledValue(
                  t.statsMaxTts,
                  facts.maxTts != null ? '${facts.maxTts} min' : null)),
          twoCol(
              LabeledValue(t.statsMaxCeiling, _m(facts.maxCeiling)),
              LabeledValue(
                  t.statsMaxCeilingTime, f1(facts.ceilingMinutes, 'min'))),
        ],
        sectionLine(),
        Text(t.tanks, style: Theme.of(context).textTheme.titleMedium),
        ...cyls.map((c) => CylinderTile(cylinder: c)),
        sectionLine(),
        LabeledValue(t.statComputer, dive.computer),
        if (dive.comments != null) ...[
          sectionLine(),
          LabeledValue(t.notes, dive.comments),
        ],
      ],
    );
  }

  String? ff(double? v) => v?.toStringAsFixed(2);
}
