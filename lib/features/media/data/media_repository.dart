import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/media/media_upload_exception.dart';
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

  /// Full upload flow; returns the READY asset. Throws an `ApiException` when a
  /// request fails and a [MediaUploadException] when the file arrived but did
  /// not become usable (refused by moderation, unreadable, or too slow).
  Future<Map<String, dynamic>> upload({
    required Uint8List bytes,
    required String mime,
    required String kind,
    void Function(double)? onProgress,
    Duration timeout = const Duration(seconds: 90),
    Duration pollEvery = const Duration(milliseconds: 900),
  }) async {
    final p = await presign(kind: kind, mime: mime, bytes: bytes.length);
    final id = p['assetId'] as String;
    final url = p['uploadUrl'] as String;
    final headers =
        (p['headers'] as Map<String, dynamic>?)?.map((k, v) => MapEntry(k, v.toString())) ??
        {'Content-Type': mime};
    try {
      await _api.bare.put<dynamic>(
        url,
        data: Stream.fromIterable([bytes]),
        options: Options(
          headers: {...headers, Headers.contentLengthHeader: bytes.length},
          contentType: mime,
        ),
        onSendProgress: (sent, total) => onProgress?.call(total == 0 ? 0 : sent / total),
      );
    } on DioException catch (e) {
      // The PUT skips the API wrapper (it may go straight to storage), so it
      // is mapped here to the errors the rest of the app understands.
      throw ApiClient.mapDioError(e);
    }
    await complete(id);
    final deadline = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(deadline)) {
      final asset = await get(id);
      final status = asset['status'] as String?;
      if (status == 'READY') return asset;
      if (status == 'REJECTED') {
        throw MediaUploadException(MediaUploadFailure.rejected, asset['error']?.toString());
      }
      if (status == 'FAILED') {
        throw MediaUploadException(MediaUploadFailure.failed, asset['error']?.toString());
      }
      await Future<void>.delayed(pollEvery);
    }
    throw const MediaUploadException(MediaUploadFailure.timeout);
  }
}

@Riverpod(keepAlive: true)
MediaRepository mediaRepository(Ref ref) => MediaRepository(ref.watch(apiClientProvider));
