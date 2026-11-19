/// Why an upload that reached the server did not produce a usable asset.
enum MediaUploadFailure {
  /// Moderation refused the picture.
  rejected,

  /// Processing failed (a corrupt or unreadable file).
  failed,

  /// The asset was still processing when the wait ran out.
  timeout,
}

class MediaUploadException implements Exception {
  const MediaUploadException(this.failure, [this.detail]);

  final MediaUploadFailure failure;

  /// The server's own wording, for logs.
  final String? detail;

  @override
  String toString() => 'MediaUploadException(${failure.name}${detail == null ? '' : ': $detail'})';
}
