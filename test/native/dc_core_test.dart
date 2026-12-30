// The native download code, from a made-up dive computer to the app's dives.
// Needs gcc and the Linux libdivecomputer (make ldc-linux); skipped without.
@TestOn('linux')
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pandive/core/models/models.dart';

const _lib = 'linux/ldc/libdivecomputer.a';

void main() {
  if (!File(_lib).existsSync()) {
    test('native core skipped (no $_lib)', () {}, skip: true);
    return;
  }
  late Directory tmp;
  late String core;

  setUpAll(() {
    tmp = Directory.systemTemp.createTempSync('pandive_native');
    core = '${tmp.path}/core';
    final r = Process.runSync('gcc', [
      '-Wall', '-Wextra', '-Werror', //
      '-Iandroid/app/src/main/cpp/include', '-Inative',
      'test/native/pandive_dc_core_test.c', _lib, '-lm', '-o', core,
    ]);
    expect(r.exitCode, 0, reason: '${r.stderr}');
  });
  tearDownAll(() => tmp.deleteSync(recursive: true));

  String run(List<String> args, {Map<String, String>? env}) {
    final r = Process.runSync(core, args, environment: env);
    expect(r.exitCode, 0, reason: '${r.stderr}');
    return r.stdout as String;
  }

  Map<String, dynamic> download(
          {String product = 'Perdix', String from = '', int max = 0,
          Map<String, String>? env}) =>
      jsonDecode(run(['download', 'Shearwater', product, from, '$max'],
          env: env)) as Map<String, dynamic>;

  List<DownloadedDive> dives(Map<String, dynamic> j) => [
        for (final d in j['dives'] as List<dynamic>)
          DownloadedDive.fromJson(d as Map<String, dynamic>),
      ];

  test('the name it advertises gives the model', () {
    expect(run(['match', 'Perdix']), 'Shearwater\tPerdix');
    expect(run(['match', 'My headphones']), '');
  });

  test('a dive arrives whole', () {
    final j = download();
    expect(j['error'], isNull);
    expect(j['count'], 3);
    final d = dives(j).first;
    expect(d.fingerprint, 'ab03');
    expect(d.datetime, DateTime(2024, 5, 9, 10, 3, 7));
    expect((d.divetimeSec, d.maxDepth, d.avgDepth, d.tempMin),
        (120, 30.46, null, null));
    expect([for (final g in d.gasmixes) (g.o2, g.he)], [(0.21, 0), (0.5, 0)]);
    final [first, deco, last] = d.samples;
    expect((first.depth, first.temp, first.ndl, first.tts, first.ceiling),
        (1.5, 18.4, 51, null, 0));
    expect((deco.temp, deco.ndl, deco.tts, deco.ceiling), (null, null, 7, 6));
    expect((deco.ppo2, deco.cns, deco.pressure, deco.rbt), (0.85, 12, 150, 25));
    expect([first.gasIndex, deco.gasIndex, last.gasIndex], [0, 0, 1]);
    // Nothing carries over but the gas.
    expect((last.ndl, last.tts, last.ppo2, last.rbt), (null, null, null, null));
  });

  test('only those after the last one downloaded, or as many as asked', () {
    List<String> prints(Map<String, dynamic> j) =>
        [for (final d in dives(j)) d.fingerprint];
    expect(prints(download(from: 'ab01')), ['ab03', 'ab02']);
    expect(prints(download(max: 1)), ['ab03']);
  });

  test('failures say what happened', () {
    expect(download(product: 'Nope')['error'],
        'Unsupported model: Shearwater Nope');
    expect(download(env: {'SILENT': '1'})['error'],
        startsWith('Could not open the device'));
  });
}
