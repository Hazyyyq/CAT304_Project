import 'dart:convert';
import 'dart:typed_data';

import 'package:firebase_storage/firebase_storage.dart';

// Legacy Firestore fallback imports (commented out after moving to Firebase Storage):
// import 'dart:ui' as ui;
// import 'package:cloud_firestore/cloud_firestore.dart';
// import 'evidence_upload_service.dart';
// import 'firestore_service.dart';

typedef StorageBytesUploader = Future<String> Function(
  Uint8List bytes, {
  required String path,
  required String contentType,
});

class ReportMediaService {
  static const int maxUploadBytes = 10 * 1024 * 1024;
  static const int _maxCacheEntries = 40;
  static final Map<String, Uint8List> _memoryCache = <String, Uint8List>{};

  final StorageBytesUploader? uploader;

  ReportMediaService({this.uploader});

  static Uint8List? decodeDataImage(String raw) {
    final trimmed = raw.trim();
    if (!trimmed.startsWith('data:image/')) return null;
    final commaIdx = trimmed.indexOf(';base64,');
    if (commaIdx == -1) return null;
    final b64Part = trimmed.substring(commaIdx + ';base64,'.length).trim();
    if (b64Part.isEmpty) return null;
    try {
      final decoded = base64Decode(b64Part);
      return decoded.isEmpty ? null : decoded;
    } catch (_) {
      return null;
    }
  }

  static String? extractMimeTypeFromDataUrl(String raw) {
    final trimmed = raw.trim();
    if (!trimmed.startsWith('data:image/')) return null;
    final semiIdx = trimmed.indexOf(';');
    if (semiIdx == -1) return null;
    final mime = trimmed.substring('data:'.length, semiIdx).trim().toLowerCase();
    return mime.startsWith('image/') ? mime : null;
  }

  static String detectImageMimeType(Uint8List bytes) {
    if (bytes.length >= 4 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return 'image/png';
    }
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return 'image/webp';
    }
    return 'image/jpeg';
  }

  static String extensionForMimeType(String mimeType) {
    switch (mimeType.trim().toLowerCase()) {
      case 'image/png':
        return 'png';
      case 'image/webp':
        return 'webp';
      default:
        return 'jpg';
    }
  }

  static String buildStoragePath({
    required String reportId,
    required String kind,
    required String mimeType,
    int? timestampMs,
  }) {
    final safeReportId = reportId
        .trim()
        .replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    final folder = safeReportId.isEmpty ? 'unassigned' : safeReportId;
    final safeKind = kind.trim().replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    final prefix = safeKind.isEmpty ? 'image' : safeKind;
    final ts = timestampMs ?? DateTime.now().millisecondsSinceEpoch;
    final ext = extensionForMimeType(mimeType);
    return 'reports/$folder/${prefix}_$ts.$ext';
  }

  static void _cacheBytes(String key, Uint8List bytes) {
    if (_memoryCache.length >= _maxCacheEntries) {
      _memoryCache.remove(_memoryCache.keys.first);
    }
    _memoryCache[key] = bytes;
  }

  static Uint8List? getCachedBytes(String rawRef) =>
      _memoryCache[rawRef.trim()];

  static void clearCache() => _memoryCache.clear();

  Future<String> uploadImageBytes(
    Uint8List bytes, {
    required String reportId,
    String kind = 'original',
    String? mimeType,
  }) async {
    if (bytes.isEmpty) return '';
    if (bytes.length >= maxUploadBytes) {
      throw ArgumentError('Image exceeds the 10 MB upload limit.');
    }
    final resolvedMime =
        (mimeType != null && mimeType.trim().startsWith('image/'))
            ? mimeType.trim().toLowerCase()
            : detectImageMimeType(bytes);
    final path = buildStoragePath(
      reportId: reportId,
      kind: kind,
      mimeType: resolvedMime,
    );

    final String downloadUrl;
    if (uploader != null) {
      downloadUrl = await uploader!(
        bytes,
        path: path,
        contentType: resolvedMime,
      );
    } else {
      final ref = FirebaseStorage.instance.ref(path);
      await ref
          .putData(bytes, SettableMetadata(contentType: resolvedMime))
          .timeout(const Duration(seconds: 30));
      downloadUrl = await ref.getDownloadURL().timeout(
            const Duration(seconds: 15),
          );
    }
    _cacheBytes(downloadUrl, bytes);
    return downloadUrl;
  }

  Future<String> storeImageDataUrl(
    String dataUrl, {
    String reportId = '',
    String kind = 'original',
  }) async {
    final trimmed = dataUrl.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }

    final bytes = decodeDataImage(trimmed);
    if (bytes == null || bytes.isEmpty) return '';
    final mime = extractMimeTypeFromDataUrl(trimmed);
    return uploadImageBytes(
      bytes,
      reportId: reportId,
      kind: kind,
      mimeType: mime,
    );
  }

  Future<Uint8List?> loadStorageUrlBytes(
    String rawUrl, {
    int maxSizeBytes = 15 * 1024 * 1024,
  }) async {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return null;
    final cached = _memoryCache[trimmed];
    if (cached != null) return cached;

    try {
      final bytes = await FirebaseStorage.instance
          .refFromURL(trimmed)
          .getData(maxSizeBytes)
          .timeout(const Duration(seconds: 20));
      if (bytes != null && bytes.isNotEmpty) {
        _cacheBytes(trimmed, bytes);
      }
      return bytes;
    } catch (_) {
      return null;
    }
  }

  /* Legacy Firestore report_media fallback (uncomment to revert if needed):
  static const String refPrefix = 'report_media:';
  static const int inlineMaxDataUrlLength = 750000;
  static const int inlineDualImageMaxBytes = 240000;
  static const int inlineDualImageMaxDataUrlLength = 380000;

  static bool isMediaRef(String raw) => raw.trim().startsWith(refPrefix);

  static String? extractMediaDocId(String raw) {
    final trimmed = raw.trim();
    if (!trimmed.startsWith(refPrefix)) return null;
    final id = trimmed.substring(refPrefix.length).trim();
    return id.isEmpty ? null : id;
  }

  Future<Uint8List?> loadMediaBytes(String rawRef) async {
    final trimmed = rawRef.trim();
    if (trimmed.isEmpty) return null;
    final cached = _memoryCache[trimmed];
    if (cached != null) return cached;
    final mediaId = extractMediaDocId(trimmed);
    if (mediaId == null) return null;
    final snap = await firestoreDb.collection('report_media').doc(mediaId).get();
    if (!snap.exists) return null;
    final dataUrl = snap.data()?['dataUrl']?.toString() ?? '';
    final bytes = decodeDataImage(dataUrl);
    if (bytes != null && bytes.isNotEmpty) _cacheBytes(trimmed, bytes);
    return bytes;
  }
  */
}
