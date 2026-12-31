/// Interactive gas planner: preloads the averages (RMV, depth, time) of
/// a selection and recomputes when any value or the cylinder list changes.
/// Logic in `logic/gas_plan.dart`.
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/text/decimal.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/features/plan/logic/gas_plan.dart';
import 'package:pandive/features/dive_types/widgets/dive_type_picker_field.dart';
import 'package:pandive/features/plan/widgets/plan_cylinders_field.dart';
import 'package:pandive/features/plan/widgets/plan_inputs.dart';
import 'package:pandive/features/plan/widgets/plan_results.dart';
import 'package:pandive/l10n/app_localizations.dart';

class PlanDiveScreen extends StatefulWidget {
  final DivemateDb db;
  final double? rmv;
  final double? avgDepth;
  final double? avgTime;
  final ReserveRule initialRule;

  const PlanDiveScreen({
    super.key,
    required this.db,
    this.rmv,
    this.avgDepth,
    this.avgTime,
    this.initialRule = ReserveRule.bar35,
  });

  @override
  State<PlanDiveScreen> createState() => _PlanDiveScreenState();
}

class _PlanDiveScreenState extends State<PlanDiveScreen> {
  late final rmv = _ctrl(_fmt(widget.rmv, 1));
  late final depth = _ctrl(_fmt(widget.avgDepth, 1));
  late final time = _ctrl(_fmt(widget.avgTime, 0));
  final start = TextEditingController(text: '200');
  final custom = TextEditingController(text: '35');
  late ReserveRule rule = widget.initialRule;
  final List<PlanCyl> _cyls = [];
  String? typeName;

  TextEditingController _ctrl(String text) =>
      TextEditingController(text: text)..addListener(_rebuild);
  void _rebuild() => setState(() {});

  @override
  void initState() {
    super.initState();
    for (final c in [start, custom]) {
      c.addListener(_rebuild);
    }
    _cyls.add(_newCyl());
  }

  PlanCyl _newCyl({String text = '', bool reserve = true}) {
    final c = PlanCyl(text: text, reserve: reserve);
    c.litres.addListener(_rebuild);
    return c;
  }

  @override
  void dispose() {
    for (final c in [rmv, depth, time, start, custom]) {
      c.dispose();
    }
    for (final c in _cyls) {
      c.dispose();
    }
    super.dispose();
  }

  static String _fmt(double? v, int d) => v == null ? '' : v.toStringAsFixed(d);
  Future<void> _pickType() async {
    final chosen = await showDiveTypePicker(context, widget.db.listDiveTypes());
    if (chosen == null) return;
    final tanks = chosen.tanks.where((t) => (t.size ?? 0) > 0).toList();
    if (tanks.isEmpty) return;
    setState(() {
      for (final c in _cyls) {
        c.dispose();
      }
      _cyls
        ..clear()
        ..addAll(tanks.map((t) => _newCyl(text: _fmt(t.size, 1))));
      typeName = chosen.name;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final plan = computeGasPlan(
      rmv: parseDecimal(rmv.text),
      avgDepthM: parseDecimal(depth.text),
      timeMin: parseDecimal(time.text),
      cylinders: [
        for (final c in _cyls)
          PlanCylinder(parseDecimal(c.litres.text) ?? 0, keepsReserve: c.reserve),
      ],
      startBar: parseDecimal(start.text),
      rule: rule,
      customBar: parseDecimal(custom.text),
    );
    return Scaffold(
      appBar: AppBar(title: Text(t.planTitle)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          PlanInputs(
            rmv: rmv,
            depth: depth,
            time: time,
            start: start,
            custom: custom,
            typeName: typeName,
            typeNotes: widget.db.diveTypeNotes(typeName),
            onPickType: _pickType,
            onClearType: () => setState(() => typeName = null),
            rule: rule,
            onRuleChanged: (r) => setState(() => rule = r),
            cylinders: _cyls,
            onToggleCyl: (c) => setState(() => c.reserve = !c.reserve),
            onRemoveCyl: (c) => setState(() {
              _cyls.remove(c);
              c.dispose();
            }),
            onAddCyl: () => setState(() => _cyls.add(_newCyl())),
          ),
          const SizedBox(height: 8),
          PlanResults(plan: plan),
        ],
      ),
    );
  }
}
