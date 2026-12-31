/// Dive numbering settings: automatic yes/no and first number. Stored
/// in the DB (the same on all synced devices).
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/services/data_revision.dart';
import 'package:pandive/core/widgets/dialogs/name_dialog.dart';
import 'package:pandive/core/widgets/report_errors.dart';
import 'package:pandive/l10n/app_localizations.dart';

class NumberingControl extends StatefulWidget {
  final DivemateDb db;
  const NumberingControl({super.key, required this.db});

  @override
  State<NumberingControl> createState() => _NumberingControlState();
}

class _NumberingControlState extends State<NumberingControl> {
  DivemateDb get db => widget.db;

  Future<void> _change(int Function() write) => reportSaveErrors(context, () {
    final n = write();
    bumpDataRevision();
    setState(() {});
    if (n > 0) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(AppLocalizations.of(context).renumberResult(n))));
    }
  });

  void _setAuto(bool v) => _change(() => db.setAutoNumber(v));

  Future<void> _editFirst() async {
    final t = AppLocalizations.of(context);
    final v = await numberDialog(context, t.firstDiveNumber,
        initial: db.firstNumber, helperText: t.firstDiveNumberHint);
    if (v == null || v == db.firstNumber || !mounted) return;
    await _change(() => db.setFirstNumber(v));
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return Column(
      children: [
        SwitchListTile(
          title: Text(t.autoNumbering),
          subtitle: Text(t.autoNumberingHint),
          value: db.autoNumber,
          onChanged: _setAuto,
        ),
        ListTile(
          title: Text(t.firstDiveNumber),
          subtitle: Text(t.firstDiveNumberHint),
          trailing: Text('${db.firstNumber}',
              style: Theme.of(context).textTheme.titleMedium),
          onTap: _editFirst,
        ),
      ],
    );
  }
}
