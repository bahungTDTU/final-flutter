import 'dart:convert';
import 'dart:typed_data';

import '../data/api.dart';

/// The cached avatar image and the server revision it belongs to.
class AvatarState {
  Uint8List? bytes;
  int revision = 0;
  String? error;

  void reset() {
    bytes = null;
    revision = 0;
    error = null;
  }

  void restore(Object? cached) {
    if (cached is! Map) return;
    final stored = cached['revision'];
    revision = stored is int ? stored : 0;
    final encoded = cached['data'];
    if (encoded is! String) return;
    try {
      bytes = base64Decode(encoded);
    } on FormatException {
      // A missing image is fetched on sync even if the revision matches.
      bytes = null;
    }
  }

  Map<String, dynamic> toCache() => {
    'revision': revision,
    'data': bytes == null ? null : base64Encode(bytes!),
  };

  /// A delayed profile response must not roll the avatar revision back.
  static Map<String, dynamic> mergeProfile(
    Map<String, dynamic> incoming,
    Map<String, dynamic>? current,
  ) {
    if ((incoming['avatar_revision'] as int? ?? 0) <
        (current?['avatar_revision'] as int? ?? 0)) {
      incoming['avatar_revision'] = current!['avatar_revision'];
      incoming['has_avatar'] = current['has_avatar'];
    }
    return incoming;
  }

  /// Downloads the image when the profile points at a newer revision.
  /// [latest] reads the profile again after the download.
  Future<void> refresh(
    Api api, {
    required Map<String, dynamic> profile,
    required String? token,
    required bool Function() active,
    required Object? Function() latest,
  }) async {
    final wanted = profile['avatar_revision'] as int? ?? 0;
    if (profile['has_avatar'] != true) {
      bytes = null;
      revision = wanted;
      error = null;
      return;
    }
    if (wanted == revision && bytes != null) return;
    try {
      final response = await api.binary(
        'GET',
        '/me/avatar?revision=$wanted',
        token: token!,
      );
      if (!active() || latest() != wanted) return;
      bytes = response.bodyBytes;
      revision = wanted;
      error = null;
    } catch (_) {
      if (active()) {
        error = 'Chưa tải được ảnh mới; đang dùng ảnh trên thiết bị.';
      }
    }
  }
}
