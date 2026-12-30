// Automatic numbering: consecutive, chronological, from the first number.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pandive/core/db/divemate_db.dart';

import '../support/new_dive.dart';

void main() {
  late Directory tmp;
  late DivemateDb db;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('pandive_num');
    DivemateDb.createEmpty('${tmp.path}/a.ddb').close();
    db = DivemateDb.open('${tmp.path}/a.ddb');
  });
  tearDown(() {
    db.close();
    tmp.deleteSync(recursive: true);
  });

  // Numbers in chronological order.
  List<int?> numbers() => db.listDives().reversed.map((d) => d.number).toList();

  test('a dive added later: renumbers and stays in order', () {
    newDive(db, DateTime(2024, 1, 1, 10)); // 1
    newDive(db, DateTime(2024, 1, 3, 10)); // 2
    newDive(db, DateTime(2024, 1, 2, 10)); // 3, but goes in the middle
    final mid = db.listDives()[1].id;
    expect(db.isOutOfOrder(mid), isTrue);
    expect(db.renumberPlan().length, 2);
    expect(db.autoRenumber(), 2);
    expect(numbers(), [1, 2, 3]);
    expect(db.isOutOfOrder(mid), isFalse);
  });

  test('deleting one closes the gap; restoring it puts it back in place', () {
    for (var d = 1; d <= 4; d++) {
      newDive(db, DateTime(2024, 1, d, 10));
    }
    final second = db.listDives().reversed.elementAt(1).id;
    db.deleteDives([second]);
    db.autoRenumber();
    expect(numbers(), [1, 2, 3]);
    db.restoreDives([second]);
    db.autoRenumber();
    expect(numbers(), [1, 2, 3, 4]);
    expect(db.getDive(second)!.number, 2);
  });

  test('first number: the current lowest by default, and changing it renumbers',
      () {
    newDive(db, DateTime(2024, 1, 1, 10), number: 87);
    newDive(db, DateTime(2024, 1, 2, 10), number: 90);
    expect(db.firstNumber, 87);
    db.autoRenumber();
    expect(numbers(), [87, 88]);
    expect(db.setFirstNumber(1), 2);
    expect(numbers(), [1, 2]);
  });

  test('deleting the first dive does not move the first number', () {
    newDive(db, DateTime(2024, 1, 1, 10), number: 10);
    newDive(db, DateTime(2024, 1, 2, 10), number: 11);
    db.deleteDives([db.listDives().last.id]);
    db.autoRenumber();
    db.purgeDives([db.listDeletedDives().first.id]);
    db.autoRenumber();
    expect(numbers(), [10]);
  });

  test('turned off: no renumbering; changing it moves the sync stamp', () {
    newDive(db, DateTime(2024, 1, 2, 10));
    newDive(db, DateTime(2024, 1, 1, 10));
    final before = db.lastWriteRaw;
    sleep(const Duration(milliseconds: 5));
    db.setAutoNumber(false);
    expect(db.autoNumber, isFalse);
    expect(db.lastWriteRaw, isNot(before));
    expect(db.autoRenumber(), 0);
    expect(numbers(), [2, 1]);
    expect(db.setAutoNumber(true), 2);
    expect(numbers(), [1, 2]);
  });

  test('number of a new dive according to its date', () {
    newDive(db, DateTime(2024, 1, 1, 10));
    newDive(db, DateTime(2024, 1, 3, 10));
    expect(db.numberForNewDive(DateTime(2024, 1, 2, 9)), 2);
    expect(db.numberForNewDive(DateTime(2024, 2, 1)), 3);
  });
}
