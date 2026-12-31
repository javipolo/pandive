// Cutting dive-log XML into per-dive pieces (xml_dive_chunks.dart).
import '../support/temp_logbook.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pandive/core/import/subsurface_import.dart';
import 'package:pandive/core/import/xml_dive_chunks.dart';
import 'package:xml/xml.dart';

void main() {
  test('finds <dive> but not divecomputer/dives/diver/divesite', () {
    const xml = '<uddf><diver><owner/></diver><divesite/>'
        '<dives><dive id="1"><divecomputer model="x"/><divenumber>1</divenumber></dive>'
        '<dive id="2"/><dive>\n<depth>3</depth></dive></dives></uddf>';
    final parts = [
      for (final (s, e) in xmlElementRanges(xml, 'dive')) xml.substring(s, e)
    ];
    expect(parts, [
      '<dive id="1"><divecomputer model="x"/><divenumber>1</divenumber></dive>',
      '<dive id="2"/>',
      '<dive>\n<depth>3</depth></dive>',
    ]);
  });

  test('xmlSection parses only that section', () {
    const xml = '<divelog><divesites><site uuid="a"/></divesites>'
        '<dives><dive date="x"><unclosed></dive></dives></divelog>';
    final doc = xmlSection(xml, 'divesites');
    expect(doc?.findAllElements('site').single.getAttribute('uuid'), 'a');
    expect(xmlSection(xml, 'gasdefinitions'), isNull);
  });

  test('a broken dive is counted and the rest are read', () async {
    const xml = """<divelog><dives>
<dive number='1' date='2024-05-01' time='10:30:00' duration='42:00 min'></dive>
<dive number='2' date='2024-05-02'><notes>a & <b></notes></dive>
</dives></divelog>""";
    final file = openDiveXml(xml);
    final db = tempLogbook();
    final r = await file.review(db);
    expect((r.rows.length, r.unreadable), (1, 1));
    expect(await file.importInto(db), 1);
  });
}
