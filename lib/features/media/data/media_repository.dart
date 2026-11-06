import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/network/api_client.dart';
import '../../../core/providers/core_providers.dart';

part 'media_repository.g.dart';

/// presign → PUT bytes → complete → poll until READY.
class MediaRepository {
  MediaRepository(this._api);

  final ApiClient _api;

  Future<Map<String, dynamic>> presign({
    required String kind,
    required String mime,
    required int bytes,
    String? attribution,
  }) => _api.post(
    '/media/presign',
    data: {'kind': kind, 'mime': mime, 'bytes': bytes, 'attribution': ?attribution},
    parse: asJson,
  );

  Future<Map<String, dynamic>> complete(String id, {int? startMs, int? endMs}) =>
      _api.post('/media/$id/complete', data: {'startMs': ?startMs, 'endMs': ?endMs}, parse: asJson);

  Future<Map<String, dynamic>> get(String id) => _api.get('/media/$id', parse: asJson);

  Future<void> delete(String id) => _api.delete('/media/$id', parse: (_) {});

  /// Full upload flow; returns the READY asset or throws with the server's error.
  Future<Map<String, dynamic>> upload({
    required Uint8List bytes,
    required String mime,
    required String kind,
    void Function(double)? onProgress,
    Duration timeout = const Duration(seconds: 90),
  }) async {
    final p = await presign(kind: kind, mime: mime, bytes: bytes.length);
    final id = p['assetId'] as String;
    final url = p['uploadUrl'] as String;
    final headers =
        (p['headers'] as Map<String, dynamic>?)?.map((k, v) => MapEntry(k, v.toString())) ??
        {'Content-Type': mime};
    await _api.bare.put<dynamic>(
      url,
      data: Stream.fromIterable([bytes]),
      options: Options(
        headers: {...headers, Headers.contentLengthHeader: bytes.length},
        contentType: mime,
      ),
      onSendProgress: (sent, total) => onProgress?.call(total == 0 ? 0 : sent / total),
    );
    await complete(id);
    final deadline = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(deadline)) {
      final asset = await get(id);
      final status = asset['status'] as String?;
      if (status == 'READY') return asset;
      if (status == 'FAILED' || status == 'REJECTED') {
        throw StateError(asset['error']?.toString() ?? status!);
      }
      await Future<void>.delayed(const Duration(milliseconds: 900));
    }
    throw StateError('upload timeout');
  }
}

@Riverpod(keepAlive: true)
MediaRepository mediaRepository(Ref ref) => MediaRepository(ref.watch(apiClientProvider));
