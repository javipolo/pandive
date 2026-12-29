/// Dive detail with swipe navigation (previous/next),
/// keeping the vertical scroll position when switching dives.
library;

import 'package:material_ui/material_ui.dart';

import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/models/models.dart';
import 'package:pandive/features/dives/logic/export/export_dive.dart';
import 'package:pandive/features/dives/widgets/detail/dive_detail_body.dart';
import 'package:pandive/features/sites/screens/site_info_screen.dart';
import 'package:pandive/features/sites/screens/sites_map_screen.dart';
import 'package:pandive/l10n/app_localizations.dart';
import 'package:pandive/features/dives/screens/dive_editor_screen.dart';

class DiveDetailScreen extends StatefulWidget {
  final DivemateDb db;
  final List<Dive> dives;
  final int initialIndex;

  const DiveDetailScreen({
    super.key,
    required this.db,
    required this.dives,
    required this.initialIndex,
  });

  @override
  State<DiveDetailScreen> createState() => _DiveDetailScreenState();
}

class _DiveDetailScreenState extends State<DiveDetailScreen> {
  late final PageController _pageCtrl =
      PageController(initialPage: widget.initialIndex);
  late final List<Dive> _dives = [...widget.dives];
  late int _index = widget.initialIndex;
  final Map<int, ScrollController> _ctrls = {};
  double _offset = 0; // vertical scroll shared between dives

  DivemateDb get db => widget.db;

  ScrollController _bodyController(int i) => _ctrls.putIfAbsent(i, () {
        final c = ScrollController(initialScrollOffset: _offset);
        c.addListener(() {
          if (c.hasClients) _offset = c.offset;
        });
        return c;
      });

  @override
  void dispose() {
    _pageCtrl.dispose();
    for (final c in _ctrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _onPageChanged(int i) {
    setState(() => _index = i);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = _ctrls[i];
      if (c != null && c.hasClients) {
        c.jumpTo(_offset.clamp(0, c.position.maxScrollExtent));
      }
    });
  }

  Future<void> _edit() async {
    final dive = _dives[_index];
    final saved = await Navigator.of(context).push<int>(
      MaterialPageRoute(builder: (_) => DiveEditorScreen(db: db, dive: dive)),
    );
    if (saved != null) {
      final reloaded = db.getDive(dive.id);
      if (reloaded != null && mounted) setState(() => _dives[_index] = reloaded);
    }
  }

  Future<void> _openSite(Dive dive) async {
    if (dive.placeId == null) return;
    final site = db.getSite(dive.placeId!);
    if (site == null) return;
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) =>
          SiteInfoScreen(db: db, sites: [site], initialIndex: 0),
    ));
    final reloaded = db.getDive(dive.id);
    if (reloaded != null && mounted) setState(() => _dives[_index] = reloaded);
  }

  void _openSiteMap(Dive dive) {
    final t = AppLocalizations.of(context);
    final site = dive.placeId != null ? db.getSite(dive.placeId!) : null;
    if (site == null || !site.hasCoords) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(t.noLocation)));
      return;
    }
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => SitesMapScreen(db: db, sites: [site], title: site.name),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final dive = _dives[_index];
    return Scaffold(
      appBar: AppBar(
        title: Text(dive.place ?? t.dive),
        actions: [
          if (dive.placeId != null)
            IconButton(
                tooltip: t.site,
                icon: const Icon(Icons.place_outlined),
                onPressed: () => _openSite(dive)),
          IconButton(
              tooltip: t.viewOnMap,
              icon: const Icon(Icons.map_outlined),
              onPressed: () => _openSiteMap(dive)),
          if (canExportDive)
            IconButton(
                tooltip: t.exportDive,
                icon: const Icon(Icons.ios_share),
                onPressed: () => exportDive(context, db, dive)),
          IconButton(
              tooltip: t.edit, icon: const Icon(Icons.edit), onPressed: _edit),
        ],
      ),
      body: PageView.builder(
        controller: _pageCtrl,
        physics: const _CalmPagePhysics(),
        itemCount: _dives.length,
        onPageChanged: _onPageChanged,
        itemBuilder: (context, i) => DiveDetailBody(
          db: db,
          dive: _dives[i],
          controller: _bodyController(i),
        ),
      ),
    );
  }
}

/// Requires more horizontal drag before turning the page, so that
/// vertical scrolling doesn't switch dives by accident.
class _CalmPagePhysics extends PageScrollPhysics {
  const _CalmPagePhysics({super.parent});

  @override
  _CalmPagePhysics applyTo(ScrollPhysics? ancestor) =>
      _CalmPagePhysics(parent: buildParent(ancestor));

  @override
  double get dragStartDistanceMotionThreshold => 24.0;
}
