/// Main screen with tab navigation: dives, sites, stats.
library;

import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:pandive/core/services/data_revision.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/services/app_update.dart';
import 'package:pandive/core/services/doc_notifications.dart';
import 'package:pandive/core/services/home_navigation.dart';
import 'package:pandive/features/home/logic/opened_file.dart';
import 'package:pandive/core/settings/settings.dart';
import 'package:pandive/core/storage/documents_storage.dart';
import 'package:pandive/features/dives/screens/filtered_dives_screen.dart';
import 'package:pandive/features/documents/screens/documents_screen.dart';
import 'package:pandive/features/documents/screens/document_detail_screen.dart';
import 'package:pandive/features/import/logic/import_from_file.dart';
import 'package:pandive/features/import/screens/preview_ddb_screen.dart';
import 'package:pandive/features/home/widgets/home_drawer.dart';
import 'package:pandive/features/home/widgets/home_app_bar.dart';
import 'package:pandive/features/home/widgets/home_nav_bar.dart';
import 'package:pandive/features/home/widgets/home_tabs.dart';
import 'package:pandive/features/sites/screens/sites_map_screen.dart';
import 'package:pandive/l10n/app_localizations.dart';

class HomeScreen extends StatefulWidget {
  final DivemateDb db;
  final Settings settings;
  final VoidCallback onChangeDb;
  final Future<void> Function(List<int> bytes) onReplaceContent;
  final Future<void> Function(String path) onReplaceDb;
  const HomeScreen({
    super.key,
    required this.db,
    required this.settings,
    required this.onChangeDb,
    required this.onReplaceContent,
    required this.onReplaceDb,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  HomeSection _section = HomeSection.dives;
  bool _searching = false;
  String _query = '';
  bool _collapseAll = false;
  bool _sortByDives = false;
  final _searchCtrl = TextEditingController();
  StreamSubscription<String>? _openSub;

  @override
  void initState() {
    super.initState();
    OpenedFile.consume().then((p) {
      if (p != null && mounted) _onOpened(p);
    });
    _openSub = OpenedFile.events().listen((p) {
      if (mounted) _onOpened(p);
    });
    // Reschedules expiry notifications and opens the document if the app was launched by
    // tapping a notification (cold start).
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      _onTappedDoc(); // tapped before this screen was there to listen
      syncDocNotifications(widget.db, AppLocalizations.of(context));
      final coldId = await consumeNotificationLaunch();
      if (coldId != null && mounted) _openDocById(coldId);
    });
    // Notification tapped with the app open/in the background.
    tappedDocId.addListener(_onTappedDoc);
    homeSectionRequest.addListener(_onSectionRequest);
    checkForUpdate(); // newer release on GitHub? (once per run, silent)
  }

  void _onSectionRequest() {
    final section = homeSectionRequest.value;
    if (section == null || !mounted) return;
    homeSectionRequest.value = null;
    _go(section);
  }

  void _onTappedDoc() {
    final id = tappedDocId.value;
    if (id == null || !mounted) return;
    tappedDocId.value = null;
    _openDocById(id);
  }

  // Opens the Documents section and, if the document exists, its detail on top.
  Future<void> _openDocById(int id) async {
    final nav = Navigator.of(context);
    nav.push(MaterialPageRoute(builder: (_) => DocumentsScreen(db: widget.db)));
    final doc = widget.db.getDocument(id);
    if (doc == null) return;
    final dir = await documentsDir();
    if (!mounted) return;
    nav.push(MaterialPageRoute(
        builder: (_) => DocumentDetailScreen(
            db: widget.db, doc: doc, imagePath: docPath(dir.path, doc.fileName))));
  }

  // File shared/opened with PanDive: a .ddb opens its preview; SSI CSV, sites
  // JSON and .ssrf go to their import.
  void _onOpened(String path) => openIncomingFile(
      context,
      widget.db,
      path,
      (p) => Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => PreviewDdbScreen(
              path: p,
              settings: widget.settings,
              db: widget.db,
              onReplace: widget.onReplaceDb))));

  @override
  void dispose() {
    tappedDocId.removeListener(_onTappedDoc);
    homeSectionRequest.removeListener(_onSectionRequest);
    _openSub?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _exitSearch() {
    _searchCtrl.clear();
    setState(() {
      _searching = false;
      _query = '';
    });
  }

  // Switches section (bottom bar or side menu) and reloads data.
  void _go(HomeSection section) {
    bumpDataRevision();
    _searchCtrl.clear();
    setState(() {
      _section = section;
      _searching = false;
      _query = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final title = switch (_section) {
      HomeSection.dives => t.navDives,
      HomeSection.sites => t.navSites,
      HomeSection.buddies => t.buddies,
      HomeSection.tags => t.tags,
      HomeSection.equipment => t.equipment,
      HomeSection.stats => t.navStats,
    };
    return Scaffold(
      drawer: HomeDrawer(
          selected: _section, onSelected: _go, db: widget.db,
          settings: widget.settings, onReplaceContent: widget.onReplaceContent,
          onChangeDb: widget.onChangeDb),
      appBar: HomeAppBar(
        db: widget.db,
        section: _section,
        title: title,
        searching: _searching,
        query: _query,
        searchCtrl: _searchCtrl,
        collapseAll: _collapseAll,
        sortByDives: _sortByDives,
        onQueryChanged: (q) => setState(() => _query = q),
        onStartSearch: () => setState(() => _searching = true),
        onExitSearch: _exitSearch,
        onToggleCollapse: () => setState(() => _collapseAll = !_collapseAll),
        onToggleSort: () => setState(() => _sortByDives = !_sortByDives),
        onMap: () => Navigator.of(context).push(MaterialPageRoute(
            builder: (_) =>
                SitesMapScreen(
                    db: widget.db,
                    onOpenDives: (s) =>
                        openSiteDives(context, widget.db, widget.settings, s)))),
      ),
      body: HomeTabs(
        db: widget.db,
        settings: widget.settings,
        section: _section,
        searching: _searching,
        query: _query,
        collapseAll: _collapseAll,
        sortByDives: _sortByDives,
      ),
      bottomNavigationBar: HomeNavBar(selected: _section, onSelected: _go),
    );
  }
}
