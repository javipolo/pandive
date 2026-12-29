// Place search of the location picker: "not found" and "couldn't ask" differ.
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pandive/features/sites/logic/find_place.dart';

void main() {
  http.Client answering(String body, [int status = 200]) =>
      MockClient((_) async => http.Response(body, status));

  test('gives the coordinates of the first match', () async {
    Uri? asked;
    final p = await findPlace('Illes Medes & co',
        client: MockClient((r) async {
      asked = r.url;
      return http.Response('[{"lat":"42.05","lon":"3.22"}]', 200);
    }));
    expect((p!.latitude, p.longitude), (42.05, 3.22));
    expect(asked!.queryParameters['q'], 'Illes Medes & co');
  });

  test('null if there is no such place', () async {
    expect(await findPlace('zzz', client: answering('[]')), isNull);
  });

  test('throws if the server fails', () {
    expect(findPlace('Medes', client: answering('busy', 503)),
        throwsA(isA<http.ClientException>()));
  });
}
