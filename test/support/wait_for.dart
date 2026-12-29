import 'package:flutter_test/flutter_test.dart';

/// Lets real async work (files, database, isolates) run until [done] holds and
/// the screen settles (not with [settle] off, for one left with a spinner).
Future<void> waitUntil(WidgetTester tester, bool Function() done,
    {bool settle = true}) async {
  final end = DateTime.now().add(const Duration(seconds: 10));
  while (!done()) {
    if (DateTime.now().isAfter(end)) fail('Still not done after 10 s');
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)));
    await tester.pump(const Duration(milliseconds: 100));
  }
  if (settle) await tester.pumpAndSettle();
}
