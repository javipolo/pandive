/// In-memory Google Drive (files API subset the app uses) over a mock HTTP
/// client, to test backup, restore and sync without a network.
library;

import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:pandive/core/services/drive/drive_backup.dart';
import 'package:pandive/core/services/drive/auth/drive_auth.dart';

class FakeFile {
  final String id;
  final String name;
  List<int> bytes;
  DateTime modified = DateTime.utc(2026);
  FakeFile(this.id, this.name, this.bytes);
}

class FakeDrive {
  final files = <FakeFile>[];

  /// Thrown (network failure) by any request while set.
  Object? failure;

  /// Status Google refuses every request with, while set.
  int? refusal;

  /// Runs before answering each request.
  Future<void> Function(http.Request)? onRequest;
  int _next = 1;

  final auth = FakeDriveAuth();

  /// The app's service talking to this Drive, already signed in.
  late final service =
      DriveBackupService.withAuth(auth, MockClient(_handle));

  FakeFile put(String name, List<int> bytes) {
    final f = FakeFile('id${_next++}', name, bytes);
    files.add(f);
    return f;
  }

  FakeFile? named(String name) =>
      files.where((f) => f.name == name).firstOrNull;

  Future<http.Response> _handle(http.Request r) async {
    await onRequest?.call(r);
    if (failure != null) throw failure!;
    if (refusal case final status?) {
      return http.Response('{"error":{"code":$status,"message":"no"}}', status,
          headers: {'content-type': 'application/json'});
    }
    final path = r.url.path;
    final id = path.endsWith('/files') ? null : r.url.pathSegments.last;
    if (r.method == 'GET' && id == null) return _list(r.url.queryParameters['q']!);
    if (r.method == 'GET') {
      return http.Response.bytes(files.firstWhere((f) => f.id == id).bytes, 200,
          headers: {'content-type': 'application/octet-stream'});
    }
    if (r.method == 'DELETE') {
      files.removeWhere((f) => f.id == id);
      return http.Response('', 204);
    }
    // Create/update: multipart/related, JSON metadata + base64 content.
    if (!path.startsWith('/upload/')) {
      return _json(_meta(put((jsonDecode(r.body) as Map)['name'] as String, [])));
    }
    final boundary = RegExp('boundary="?([^";]+)').firstMatch(r.headers['content-type']!)![1]!;
    final parts = [
      for (final p in r.body.split('--$boundary').skip(1).take(2))
        p.substring(p.indexOf('\r\n\r\n') + 4).trim(),
    ];
    final bytes = base64.decode(parts[1]);
    if (id == null) {
      return _json(_meta(put((jsonDecode(parts[0]) as Map)['name'] as String, bytes)));
    }
    return _json(_meta(files.firstWhere((f) => f.id == id)..bytes = bytes));
  }

  http.Response _list(String q) {
    final equal = RegExp(r"name='([^']+)'").firstMatch(q)?[1];
    final contains = RegExp(r"name contains '([^']+)'").firstMatch(q)?[1];
    return _json({
      'files': [
        for (final f in files)
          if ((equal == null || f.name == equal) &&
              (contains == null || f.name.contains(contains)))
            _meta(f),
      ],
    });
  }

  Map<String, Object?> _meta(FakeFile f) => {
        'id': f.id,
        'name': f.name,
        'md5Checksum': md5.convert(f.bytes).toString(),
        'modifiedTime': f.modified.toIso8601String(),
      };

  http.Response _json(Object o) => http.Response(jsonEncode(o), 200,
      headers: {'content-type': 'application/json; charset=utf-8'});
}

/// A Google session that is always there, until its token is refused.
class FakeDriveAuth implements DriveAuth {
  /// Thrown by [signIn] while set.
  Object? signInFailure;

  @override
  final ValueNotifier<bool> needsSignIn = ValueNotifier(false);
  @override
  bool get configured => true;
  @override
  bool get connected => !needsSignIn.value;
  @override
  String? get email => null;
  @override
  Future<void> prepare() async {}
  @override
  Future<bool> restore() async => connected;
  @override
  Future<void> signIn({required String doneText}) async {
    if (signInFailure case final e?) throw e;
    needsSignIn.value = false;
  }
  @override
  Future<void> signOut() async => needsSignIn.value = true;
  @override
  Future<String?> accessToken() async => connected ? 'token' : null;
  @override
  void tokenRefused() => needsSignIn.value = true;
}
