// Cutting dive-log XML into per-dive pieces (xml_dive_chunks.dart).
import 'package:flutter_test/flutter_test.dart';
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
}
