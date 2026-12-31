// Subsurface and UDDF files: reading and writing them.
import 'package:flutter_test/flutter_test.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/export/subsurface_export.dart';
import 'package:pandive/core/models/models.dart';
import '../support/temp_logbook.dart';
import '../support/import_text.dart';

void main() {
  test('importSubsurfaceXml imports UDDF', () async {
    final w = tempLogbook();
    const xml = '''<?xml version="1.0" encoding="utf-8"?>
<uddf xmlns="http://www.streit.cc/uddf/3.2/" version="3.2.0">
  <diver>
    <owner id="owner"><equipment>
    <divecomputer id="dc1"><name>Perdix</name><model>Perdix 2</model></divecomputer>
    </equipment></owner>
    <buddy id="b1"><personal><firstname>Ana</firstname><lastname>Ruiz</lastname></personal></buddy>
  </diver>
  <divesite>
    <site id="s1"><name>Cala Test</name>
    <geography><location>Costa</location><address><country>Spain</country></address>
    <latitude>41.5</latitude><longitude>2.25</longitude></geography>
    </site>
  </divesite>
  <gasdefinitions><mix id="ean32"><o2>0.32</o2><he>0.00</he></mix></gasdefinitions>
  <profiledata><repetitiongroup id="r1">
    <dive id="d1">
    <informationbeforedive>
      <link ref="s1"/><link ref="b1"/>
      <datetime>2025-08-30T13:20:17</datetime>
      <airtemperature>303.15</airtemperature>
      <equipmentused><link ref="dc1"/></equipmentused>
    </informationbeforedive>
    <tankdata><link ref="ean32"/><tankvolume>0.012</tankvolume>
      <tankpressurebegin>20000000</tankpressurebegin><tankpressureend>5000000</tankpressureend></tankdata>
    <tankdata><link ref="ean32"/></tankdata>
    <tankdata><link ref="ean32"/><tankvolume>0.000015</tankvolume></tankdata>
    <samples>
      <waypoint><depth>2.4</depth><divetime>0</divetime><temperature>300.15</temperature></waypoint>
      <waypoint><depth>13.1</depth><divetime>5</divetime></waypoint>
    </samples>
    <informationafterdive>
      <greatestdepth>13.1</greatestdepth><averagedepth>8.5</averagedepth>
      <diveduration>3670</diveduration>
      <notes><para>Summary:</para><para>Buena visibilidad</para></notes>
    </informationafterdive>
    </dive>
  </repetitiongroup></profiledata>
</uddf>''';
    expect(await importSubsurfaceXml(w, xml), 1);
    final d = w.listDives().single;
    expect(d.place, 'Cala Test');
    expect(d.country, 'Spain');
    expect(d.maxDepth, 13.1);
    expect(d.durationMin, closeTo(61.17, 0.01));
    expect(d.airTemp, closeTo(30, 1e-9));
    expect(d.comments, 'Buena visibilidad');
    expect(d.computer, 'Perdix 2');
    expect(w.diveBuddies(d.id).single.name, 'Ana Ruiz');
    // The empty <tankdata> is dropped; 0.000015 is Subsurface's litres/10⁶.
    final cyls = w.diveTanks(d.id);
    expect(cyls.length, 2);
    expect(cyls.last.size, closeTo(15, 1e-9));
    final cyl = cyls.first;
    expect(cyl.size, closeTo(12, 1e-9));
    expect(cyl.o2, closeTo(32, 1e-9));
    expect(cyl.pressureStart, 200);
    expect(w.diveProfile(d.id)?.temps.last, closeTo(27, 1e-9));
    expect(w.getSite(d.placeId!)?.lat, 41.5);
    expect(await importSubsurfaceXml(w, xml), 0);
  });

  test('importSubsurfaceXml imports site, cylinder, profile, buddies and tags', () async {
    final w = tempLogbook();
    const xml = '''
<divelog program='test' version='3'>
<divesites>
<site uuid='0000000a' name='Cala Test' gps='41.1 2.2'/>
</divesites>
<dives>
<dive number='1' date='2024-05-01' time='10:30:00' duration='42:00 min' divesiteid='0000000a' tags='cueva, deco'>
<buddy>Ana, Luis</buddy>
<cylinder size='12.0 l' o2='32.0%' start='200.0 bar' end='50.0 bar' />
<divecomputer model='OSTC'>
<depth max='30.5 m' mean='15.2 m' />
<temperature water='18.0 C' />
<sample time='0:00' depth='0.0 m' temp='20.0 C' />
<sample time='0:10' depth='5.0 m' />
<sample time='0:20' depth='10.0 m' />
</divecomputer>
<notes>buceo de prueba</notes>
</dive>
</dives>
</divelog>''';
    expect(await importSubsurfaceXml(w, xml), 1);
    expect(w.listDives().length, 1);
    final d = w.listDives().first;
    expect(d.maxDepth, 30.5);
    expect(d.place, 'Cala Test');
    expect(d.durationMin, 42.0);
    final cyl = w.diveTanks(d.id);
    expect(cyl.length, 1);
    expect(cyl.first.o2, 32.0);
    expect(w.diveBuddies(d.id).length, 2);
    expect(w.diveTags(d.id).length, 2);
    expect(w.diveProfile(d.id)?.depths.length, 3);
    // dedupe: reimporting adds nothing
    expect(await importSubsurfaceXml(w, xml), 0);
  });

  test('importSubsurfaceXml reads the current Subsurface format', () async {
    final w = tempLogbook();
    // Current Subsurface: site name as a <name> child, country as geo
    // cat 2, uuid padded with a space, depth/temperature at dive level and
    // temp only on the samples where it changes.
    const xml = '''
<divelog program='subsurface' version='3'>
<divesites>
<site uuid=' 286f2be'>
  <name><![CDATA[Siabe Besar]]></name>
  <geo cat='2' origin='2'><value><![CDATA[Indonésie]]></value></geo>
  <geo cat='1' origin='2'><value><![CDATA[Komodo]]></value></geo>
</site>
</divesites>
<dives>
<dive number='364' divesiteid=' 286f2be' date='2025-05-20' time='07:09:00' duration='60:15 min'>
  <depth max='29.600 m' mean='17.100 m' />
  <temperature air='30.3 C' water='29.4 C' />
  <buddy><![CDATA[]]></buddy>
  <notes><![CDATA[]]></notes>
  <divecomputer model='Mares Genius'>
  <sample time='0:00 min' depth='9.3 m' temp='30.3 C' />
  <sample time='0:05 min' depth='10.7 m' />
  </divecomputer>
</dive>
<dive number='1' date='2010-01-01' time='10:00:00' duration='30:00 min'>
  <location gps='41.5 2.4'>Old Format Reef</location>
  <divecomputer><sample time='0:00 min' depth='12.0 m' /></divecomputer>
</dive>
</dives>
</divelog>''';
    expect(await importSubsurfaceXml(w, xml), 2);
    final dives = w.listDives();
    final d = dives.firstWhere((d) => d.place == 'Siabe Besar');
    expect(d.country, 'Indonésie');
    expect(d.maxDepth, 29.6);
    expect(d.waterTemp, 29.4);
    expect(w.diveBuddies(d.id), isEmpty);
    expect(w.diveProfile(d.id)?.temps.last, 30.3);
    final old = dives.firstWhere((d) => d.place == 'Old Format Reef');
    expect(old.maxDepth, 12.0);
  });

  test('buildSubsurfaceXml writes XML with site, cylinder and profile', () async {
    final w = tempLogbook();
    final sid = w.createSite(SiteDraft(name: 'Cala', country: 'España'));
    w.importDownloaded(const DownloadedDive(
      fingerprint: 'x',
      datetime: null,
      maxDepth: 20,
      divetimeSec: 2400,
      gasmixes: [GasMix(0.32, 0)],
      samples: [DiveSample(0, 5, 21), DiveSample(10000, 20, 19)],
    ));
    final id = w.listDives().single.id;
    w.updateDive(id, {'PlaceID': sid, 'Place': 'Cala', 'Country': 'España'});
    w.setDiveTanks(
        id, const [Cylinder(size: 12, pressureStart: 200, pressureEnd: 50)]);
    final xml = await buildSubsurfaceXml(w);
    expect(xml, contains("<divelog program='pandive'"));
    expect(xml, contains("name='Cala'"));
    expect(xml, contains('divesiteid='));
    expect(xml, contains('<cylinder'));
    expect(xml, contains("start='200.0 bar'"));
    expect(xml, contains('<sample '));
    expect(xml, contains("sac='"));
  });

  test('what is exported is imported the same', () async {
    final from = tempLogbook(), to = tempLogbook();
    final site = from.createSite(
        const SiteDraft(name: "L'Illa & Co", lat: 41.5, lon: 2.25));
    final id = from.createDive(DiveDraft(
        when: DateTime(2024, 5, 1, 10, 30),
        durationMin: 42,
        maxDepth: 30.5,
        avgDepth: 15.25,
        waterTemp: 18,
        comments: 'a < b',
        tanks: const [
          Cylinder(size: 12, o2: 32, pressureStart: 200, pressureEnd: 50)
        ],
        tags: [Tag(id: from.findOrCreateTag('deco'), name: 'deco')]));
    from
      ..updateDive(id, {'PlaceID': site, 'Place': "L'Illa & Co"})
      ..addDiveBuddies(id, ['Ana', 'Luis']);
    expect(
        await importSubsurfaceXml(to, await buildSubsurfaceXml(from)), 1);
    final a = from.getDive(id)!, b = to.listDives().single;
    expect((b.date, b.place, b.durationMin, b.maxDepth, b.avgDepth),
        (a.date, a.place, a.durationMin, a.maxDepth, a.avgDepth));
    expect((b.waterTemp, b.comments), (a.waterTemp, a.comments));
    expect(to.getSite(b.placeId!)!.lat, closeTo(41.5, 1e-4));
    expect(to.diveBuddies(b.id).map((x) => x.name), ['Ana', 'Luis']);
    expect(to.diveTags(b.id).map((x) => x.name), ['deco']);
    final tank = to.diveTanks(b.id).single;
    expect((tank.size, tank.o2, tank.pressureStart, tank.pressureEnd),
        (12, 32, 200, 50));
  });
}
