// Dive types, tank types, tags, and renames that reach the dives.
import 'package:flutter_test/flutter_test.dart';
import 'package:pandive/core/db/divemate_db.dart';
import 'package:pandive/core/models/models.dart';
import '../support/new_dive.dart';
import '../support/temp_logbook.dart';

void main() {
  test('importHashtagsFromComments creates and assigns tags', () {
    final w = tempLogbook();
    final id = newDive(w, DateTime(2030, 1, 1, 10, 0),
      comments: 'Buceo guapo #sidemount en #cueva',
    );
    final added = w.importHashtagsFromComments();
    expect(added, 2);
    final names = w.diveTags(id).map((t) => t.name).toSet();
    expect(names, {'sidemount', 'cueva'});
    // Again: nothing new.
    expect(w.importHashtagsFromComments(), 0);
  });

  test('dive types: their dives inherit the tags, following later changes', () {
    final w = tempLogbook();
    final tagId = w.findOrCreateTag('cave');
    final own = Tag(id: w.findOrCreateTag('fun'), name: 'fun');
    final tag = Tag(id: tagId, name: 'cave');
    final typeId = w.createDiveType('Sidemount', const [], tagIds: [tag.id]);
    expect(w.listDiveTypes().single.tags.map((t) => t.id), [tagId]);
    final diveId = newDive(w, DateTime(2024, 1, 1, 10));
    w.updateDive(diveId, {'Divetype': 'sidemount'}); // case-insensitive
    w.setDiveTags(diveId, [own.id]);

    expect(w.effectiveTagsForDive(diveId).map((t) => t.name),
        ['cave', 'fun']);
    expect(w.diveTags(diveId).map((t) => t.name), ['fun']);
    expect(w.listDivesByTag(tagId).map((d) => d.id), [diveId]);
    expect(w.diveIdsWithTag('CAVE'), {diveId});
    final inh = w.inheritedTags(diveType: 'Sidemount');
    expect(inh.single.tag.id, tagId);
    expect(inh.single.source, TagSource.diveType);

    // Removing it from the type drops it from the dive.
    w.updateDiveType(typeId, 'Sidemount', const [],
        tagIds: const [], notes: null);
    expect(w.effectiveTagsForDive(diveId).map((t) => t.name), ['fun']);
    expect(w.listDivesByTag(tagId), isEmpty);

    // deleteTag / deleteDiveType clean the link.
    w.updateDiveType(typeId, 'Sidemount', const [],
        tagIds: [tag.id], notes: null);
    w.deleteTag(tagId);
    expect(w.diveTypeTags(typeId), isEmpty);
    w.deleteDiveType(typeId);
    expect(w.listDiveTypes(), isEmpty);
  });

  test('removing the hashtags keeps the lines and spacing of the comment', () {
    final w = tempLogbook();
    final id = newDive(w, DateTime(2024, 3, 1, 10),
        comments: 'Nice #wreck dive\r\n\r\nTwo  spaces\r\n#deep #night\r\nBye');
    w.importHashtagsFromComments(removeFromComments: true);
    expect(w.getDive(id)!.comments, 'Nice dive\r\n\r\nTwo  spaces\r\nBye');
    expect(w.diveTags(id).map((t) => t.name), ['deep', 'night', 'wreck']);
  });

  test('renaming a dive type renames it in its dives', () {
    final w = tempLogbook();
    final tag = Tag(id: w.findOrCreateTag('boat'), name: 'boat');
    final type = w.createDiveType('Boat', const [], tagIds: [tag.id]);
    final id = newDive(w, DateTime(2024, 3, 1, 10));
    final other = newDive(w, DateTime(2024, 3, 2, 10));
    w.setDivesType('boat', [id]);
    w.setDivesType('Shore', [other]);
    w.updateDiveType(type, 'From a boat', const [],
        tagIds: [tag.id], notes: null);
    expect(w.getDive(id)!.diveType, 'From a boat');
    expect(w.effectiveTagsForDive(id).single.name, 'boat');
    expect(w.getDive(other)!.diveType, 'Shore');
  });

  test('renaming a tag as another one joins them', () {
    final w = tempLogbook();
    final wreck = Tag(id: w.findOrCreateTag('wreck'), name: 'wreck');
    final pecio = Tag(id: w.findOrCreateTag('pecio'), name: 'pecio');
    final a = newDive(w, DateTime(2024, 3, 1, 10));
    final both = newDive(w, DateTime(2024, 3, 2, 10));
    final site = w.createSite(const SiteDraft(name: 'Boreas'));
    w.setDiveTags(a, [wreck.id]);
    w.setDiveTags(both, [wreck.id, pecio.id]);
    w.setSiteTags(site, [wreck.id]);
    w.renameTag(pecio.id, 'Wreck');
    expect(w.listTags().map((t) => t.name), ['Wreck']);
    expect(w.diveTags(a).single.id, pecio.id);
    expect(w.diveTags(both), hasLength(1));
    expect(w.siteTags(site).single.id, pecio.id);
  });

  test('cave dives are those whose tag has the word, in any language', () {
    final w = tempLogbook();
    int dive(int day, String tag) {
      final id = newDive(w, DateTime(2024, 3, day, 10));
      w.setDiveTags(id, [w.findOrCreateTag(tag)]);
      return id;
    }

    final caves = {dive(1, 'Full Cave'), dive(2, 'cueva'), dive(3, 'grotte')};
    dive(4, 'cavern');
    dive(5, 'excavation');
    expect(w.caveDiveIds(), caves);
  });

  test('dive types: create, edit, delete, and the cylinder template', () {
    final w = tempLogbook();
    final id = w.createDiveType('Sidemount', const [
      Cylinder(name: 'Izquierda', size: 11.1, material: TankMaterial.aluminium),
      Cylinder(name: 'Derecha', size: 11.1, material: TankMaterial.aluminium),
    ]);
    var types = w.listDiveTypes();
    expect(types, hasLength(1));
    expect(types.first.name, 'Sidemount');
    expect(types.first.tanks, hasLength(2));
    expect(types.first.tanks.first.name, 'Izquierda');
    expect(types.first.tanks.first.size, 11.1);
    expect(types.first.tanks.first.material, TankMaterial.aluminium);
    // Templates carry no pressures.
    expect(types.first.tanks.first.pressureStart, isNull);

    w.updateDiveType(id, 'Monobotella 15L',
        const [Cylinder(size: 15, material: TankMaterial.steel)],
        tagIds: const [], notes: null);
    types = w.listDiveTypes();
    expect(types.first.name, 'Monobotella 15L');
    expect(types.first.tanks, hasLength(1));
    expect(types.first.tanks.first.material, TankMaterial.steel);

    w.deleteDiveType(id);
    expect(w.listDiveTypes(), isEmpty);
    expect(w.diveTypeTanks(id), isEmpty);
  });

  test('updateTankPreset changes a cylinder type', () {
    final w = tempLogbook();
    final id = w.createTankPreset('S80', 11.1, TankMaterial.aluminium);
    w.updateTankPreset(id, '15L', 15, TankMaterial.steel);
    final p = w.listTankPresets().firstWhere((e) => e.id == id);
    expect(p.name, '15L');
    expect(p.litres, 15);
    expect(p.material, TankMaterial.steel);
  });

  test('renaming a site reaches its existing dives', () {
    final w = tempLogbook();
    final sid = w.createSite(SiteDraft(name: 'Cala Vella', country: 'España'));
    final did = newDive(w, DateTime(2030, 7, 1, 10, 0),
        place: 'Cala Vella',
        country: 'España',
        placeId: sid);
    w.updateSite(
        sid, const SiteDraft(name: 'Cala Nova', country: 'España'));
    final d = w.getDive(did)!;
    expect(d.place, 'Cala Nova');
  });

  test('renaming a buddy reaches the Buddy text of the dives', () {
    final w = tempLogbook();
    final bid = w.findOrCreateBuddy('Marina');
    final did = newDive(w, DateTime(2030, 8, 1, 10, 0),
        buddy: 'Marina',
        buddyIds: '$bid');
    w.renameBuddy(bid, 'Marina López');
    final d = w.getDive(did)!;
    expect(d.buddy, 'Marina López');
  });

  test('buddies are sorted ignoring accents (Àliga, Álvaro before Baliza)', () {
    final w = tempLogbook();
    w.findOrCreateBuddy('Baliza');
    w.findOrCreateBuddy('Álvaro');
    w.findOrCreateBuddy('Àliga');
    final names = w.listBuddies().map((b) => b.name).toList();
    expect(names, ['Àliga', 'Álvaro', 'Baliza']);
  });
}
