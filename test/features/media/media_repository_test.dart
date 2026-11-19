import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/media/media_upload_exception.dart';
import 'package:lamma/core/network/api_client.dart';
import 'package:lamma/core/network/api_exception.dart';
import 'package:lamma/features/media/data/media_repository.dart';

/// Storage: takes the PUT, or fails it the way [failure] says.
class _Storage implements HttpClientAdapter {
  _Storage({this.failure});

  final Object? failure;
  final List<RequestOptions> puts = [];
  final List<int> received = [];

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? body, Future<void>? c) async {
    puts.add(o);
    if (body != null) await body.forEach(received.addAll);
    final f = failure;
    if (f is int) {
      return ResponseBody.fromString(
        jsonEncode({'code': 'UPLOAD_TOKEN_INVALID', 'message': 'Upload link expired.'}),
        f,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    }
    if (f != null) throw DioException.connectionError(requestOptions: o, reason: '$f');
    return ResponseBody.fromString('{"ok":true}', 200);
  }

  @override
  void close({bool force = false}) {}
}

/// The API calls around the PUT, answered from a script of asset states.
class _Repo extends MediaRepository {
  _Repo(super._api, this.states);

  final List<Map<String, dynamic>> states;
  int polls = 0;
  bool completed = false;

  @override
  Future<Map<String, dynamic>> presign({
    required String kind,
    required String mime,
    required int bytes,
    String? attribution,
  }) async => {
    'assetId': 'm1',
    'uploadUrl': 'http://storage.test/bucket/m1',
    'headers': {'content-type': mime},
  };

  @override
  Future<Map<String, dynamic>> complete(String id, {int? startMs, int? endMs}) async {
    completed = true;
    return {'id': id, 'status': 'PROCESSING'};
  }

  @override
  Future<Map<String, dynamic>> get(String id) async {
    final state = states[polls < states.length ? polls : states.length - 1];
    polls++;
    return {'id': id, ...state};
  }
}

(_Repo, _Storage) _make(List<Map<String, dynamic>> states, {Object? failure}) {
  final api = ApiClient(
    wireLocale: () => 'en',
    accessToken: () => 'a',
    refresh: () async => null,
    onSessionExpired: () {},
    baseUrl: 'http://api.test/api',
  );
  final storage = _Storage(failure: failure);
  api.bare.httpClientAdapter = storage;
  return (_Repo(api, states), storage);
}

final _png = Uint8List.fromList(List.generate(64, (i) => i));
const _fast = Duration(milliseconds: 2);

Future<Map<String, dynamic>> _upload(_Repo repo, {Duration? timeout}) => repo.upload(
  bytes: _png,
  mime: 'image/png',
  kind: 'IMAGE',
  pollEvery: _fast,
  timeout: timeout ?? const Duration(seconds: 5),
);

void main() {
  test('sends the bytes to the presigned URL and waits for READY', () async {
    final (repo, storage) = _make([
      {'status': 'PROCESSING'},
      {'status': 'PROCESSING'},
      {'status': 'READY', 'width': 512},
    ]);
    final asset = await _upload(repo);
    expect(asset, {'id': 'm1', 'status': 'READY', 'width': 512});
    expect(repo.polls, 3);
    final put = storage.puts.single;
    expect(put.method, 'PUT');
    expect(put.uri.toString(), 'http://storage.test/bucket/m1');
    expect(put.headers['content-type'], 'image/png');
    expect(put.headers[Headers.contentLengthHeader], 64);
    expect(storage.received, _png);
  });

  test('a picture refused by moderation is a rejection, with the server wording kept', () async {
    final (repo, _) = _make([
      {'status': 'REJECTED', 'error': 'Rejected by moderation: gore'},
    ]);
    await expectLater(
      _upload(repo),
      throwsA(
        isA<MediaUploadException>()
            .having((e) => e.failure, 'failure', MediaUploadFailure.rejected)
            .having((e) => e.detail, 'detail', 'Rejected by moderation: gore'),
      ),
    );
  });

  test('a file the server cannot process is a failure', () async {
    final (repo, _) = _make([
      {'status': 'FAILED', 'error': 'unsupported image'},
    ]);
    await expectLater(
      _upload(repo),
      throwsA(
        isA<MediaUploadException>().having((e) => e.failure, 'failure', MediaUploadFailure.failed),
      ),
    );
  });

  test('an asset still processing when the wait runs out is a timeout', () async {
    final (repo, _) = _make([
      {'status': 'PROCESSING'},
    ]);
    await expectLater(
      _upload(repo, timeout: const Duration(milliseconds: 30)),
      throwsA(
        isA<MediaUploadException>().having((e) => e.failure, 'failure', MediaUploadFailure.timeout),
      ),
    );
    expect(repo.polls, greaterThan(1));
  });

  test('a PUT that cannot reach storage is a network error, and nothing is completed', () async {
    final (repo, _) = _make([
      {'status': 'READY'},
    ], failure: 'offline');
    await expectLater(_upload(repo), throwsA(isA<ApiNetworkError>()));
    expect(repo.completed, isFalse);
  });

  test('a PUT that storage refuses carries the server message', () async {
    final (repo, _) = _make([
      {'status': 'READY'},
    ], failure: 400);
    await expectLater(
      _upload(repo),
      throwsA(
        isA<ApiHttpError>()
            .having((e) => e.code, 'code', 'UPLOAD_TOKEN_INVALID')
            .having((e) => e.message, 'message', 'Upload link expired.'),
      ),
    );
    expect(repo.completed, isFalse);
  });
}
