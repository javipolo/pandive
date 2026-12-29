/// Statistics computed only over a selection of dives.
/// Uses the same template and calculations as the global stats (computeStats).
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/features/plan/logic/gas_plan.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/features/plan/screens/plan_dive_screen.dart';
import 'package:pandive/features/stats/widgets/stats_view.dart';
import 'package:pandive/l10n/app_localizations.dart';

class SelectionStatsScreen extends StatelessWidget {
  final DivemateDb db;
  final List<Dive> dives;

  /// AppBar title; defaults to "Selection stats".
  final String? title;
  const SelectionStatsScreen(
      {super.key, required this.db, required this.dives, this.title});

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final stats = db.computeStats(ids: [for (final d in dives) d.id]);
    final isCave = dives.any((d) => db
        .effectiveTagsForDive(d.id)
        .any((tag) => tag.name.toLowerCase().contains('cave') ||
            tag.name.toLowerCase().contains('cueva')));
    final rule = isCave ? ReserveRule.thirds : ReserveRule.bar35;
    return Scaffold(
      appBar: AppBar(
        title: Text(title ?? t.statsSelectedTitle),
        actions: [
          IconButton(
            icon: const Icon(Icons.calculate_outlined),
            tooltip: t.planTitle,
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => PlanDiveScreen(
                db: db,
                rmv: stats.rmvAvg,
                avgDepth: stats.avgDepth,
                avgTime: stats.avgDiveMinutes,
                initialRule: rule,
              ),
            )),
          ),
        ],
      ),
      body: StatsView(
        stats: stats,
        dates: [for (final d in dives) if (d.date != null) d.date!],
      ),
    );
  }
}
