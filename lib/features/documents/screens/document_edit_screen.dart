/// Create/edit a document's metadata: title, notes and expiry.
/// The image is already chosen (create) or doesn't change (edit).
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/text/date_formats.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/core/services/doc_notifications.dart';
import 'package:pandive/core/widgets/labeled_field.dart';
import 'package:pandive/core/widgets/report_errors.dart';
import 'package:pandive/core/widgets/save_action.dart';
import 'package:pandive/l10n/app_localizations.dart';

class DocumentEditScreen extends StatefulWidget {
  final DivemateDb db;
  final DiveDoc? doc; // null = new
  final String fileName;

  /// A new document with the image [fileName], already in `documents/`.
  const DocumentEditScreen.create(
      {super.key, required this.db, required this.fileName})
      : doc = null;

  DocumentEditScreen.edit({super.key, required this.db, required DiveDoc this.doc})
      : fileName = doc.fileName;

  @override
  State<DocumentEditScreen> createState() => _DocumentEditScreenState();
}

class _DocumentEditScreenState extends State<DocumentEditScreen> {
  late final _title = TextEditingController(text: widget.doc?.title ?? '');
  late final _notes = TextEditingController(text: widget.doc?.notes ?? '');
  late bool _expires = widget.doc?.expiryDate != null;
  late DateTime? _expiry = widget.doc?.expiryDate;

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _expiry ?? now,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 30),
    );
    if (d != null) setState(() => _expiry = d);
  }

  Future<void> _save() async {
    final t = AppLocalizations.of(context);
    final db = widget.db;
    final messenger = ScaffoldMessenger.of(context);
    void say(String text) =>
        messenger.showSnackBar(SnackBar(content: Text(text)));
    if (_title.text.trim().isEmpty) return say(t.docTitleRequired);
    if (_expires && _expiry == null) return say(t.docPickExpiry);
    final expiry = _expires ? _expiry : null;
    final saved = await reportSaveErrors(context, () {
      if (widget.doc case final doc?) {
        db.updateDocument(doc.id,
            title: _title.text, notes: _notes.text, expiryDate: expiry);
      } else {
        db.createDocument(
            title: _title.text,
            notes: _notes.text,
            expiryDate: expiry,
            fileName: widget.fileName);
      }
    });
    if (!saved || !mounted) return;
    Navigator.of(context).pop(true);
    final reminders = await syncDocNotifications(db, t);
    if (expiry != null && !reminders) say(t.docNotifOff);
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).languageCode;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.doc == null ? t.docNew : t.docEdit),
        actions: [SaveAction(saving: false, onSave: _save)],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          LabeledField(controller: _title, label: t.docTitle),
          LabeledField(controller: _notes, label: t.docNotes, maxLines: 4),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(t.docExpiresQuestion),
            value: _expires,
            onChanged: (v) => setState(() => _expires = v),
          ),
          if (_expires)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event_outlined),
              title: Text(_expiry == null
                  ? t.docPickExpiry
                  : dayFormat(locale).format(_expiry!)),
              onTap: _pickDate,
            ),
        ],
      ),
    );
  }
}
