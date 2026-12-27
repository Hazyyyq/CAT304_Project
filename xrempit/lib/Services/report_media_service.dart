import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cloud_firestore/cloud_firestore.dart';

import 'evidence_upload_service.dart';
import 'firestore_service.dart';

class ReportMediaService {
  static const String refPrefix = 'report_media:';
  static const int inlineMaxDataUrlLength = 750000;
  static const int inlineDualImageMaxBytes = 240000;
  static const int inlineDualImageMaxDataUrlLength = 380000;
  static const int _maxCacheEntries = 40;
  static final Map<String, Uint8List> _memoryCache = <String, Uint8List>{};

  static bool isMediaRef(String raw) =>
      raw.trim().startsWith(refPrefix);

  static String? extractMediaDocId(String raw) {
    final trimmed = raw.trim();
    if (!trimmed.startsWith(refPrefix)) return null;
    final id = trimmed.substring(refPrefix.length).trim();
    return id.isEmpty ? null : id;
  }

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

  static void _cacheBytes(String key, Uint8List bytes) {
    if (_memoryCache.length >= _maxCacheEntries) {
      _memoryCache.remove(_memoryCache.keys.first);
    }
    _memoryCache[key] = bytes;
  }

  static Uint8List? getCachedBytes(String rawRef) =>
      _memoryCache[rawRef.trim()];

  static void clearCache() => _memoryCache.clear();

  static Future<Uint8List> prepareBytesForFirestore(
    Uint8List bytes, {
    int maxBytes = 500000,
  }) async {
    if (bytes.length <= maxBytes) return bytes;

    Uint8List best = bytes;
    const widths = [960, 720, 560, 420, 320, 240];
    for (final targetWidth in widths) {
      try {
        final codec = await ui.instantiateImageCodec(
          bytes,
          targetWidth: targetWidth,
        );
        final frame = await codec.getNextFrame();
        final data = await frame.image.toByteData(
          format: ui.ImageByteFormat.png,
        );
        frame.image.dispose();
        codec.dispose();
        if (data == null) continue;
        final encoded = data.buffer.asUint8List();
        if (encoded.isNotEmpty && encoded.length < best.length) {
          best = encoded;
        }
        if (best.length <= maxBytes) {
          return best;
        }
      } catch (_) {
        break;
      }
    }
    return best;
  }

  static Future<String> compactDataUrlForFirestore(
    String dataUrl, {
    int maxBytes = inlineDualImageMaxBytes,
  }) async {
    final trimmed = dataUrl.trim();
    if (!trimmed.startsWith('data:image/')) return trimmed;
    final decoded = decodeDataImage(trimmed);
    if (decoded == null || decoded.length <= maxBytes) return trimmed;
    final prepared = await prepareBytesForFirestore(
      decoded,
      maxBytes: maxBytes,
    );
    if (prepared.length >= decoded.length) return trimmed;
    return 'data:image/png;base64,${base64Encode(prepared)}';
  }

  /// Stores compact images inline as `data:image/...` and offloads oversized payloads to `report_media/`.
  Future<String> storeImageDataUrl(
    String dataUrl, {
    String reportId = '',
    bool fallbackToInlineOnDenied = true,
    int? maxInlineLength,
  }) async {
    final trimmed = dataUrl.trim();
    if (trimmed.isEmpty || !trimmed.startsWith('data:image/')) {
      return trimmed;
    }

    final inlineLimit = maxInlineLength ?? inlineMaxDataUrlLength;
    if (trimmed.length <= inlineLimit) {
      return trimmed;
    }

    try {
      final doc = firestoreDb.collection('report_media').doc();
      await doc.set({
        'reportId': reportId.trim(),
        'dataUrl': trimmed,
        'createdAt': FieldValue.serverTimestamp(),
      }).timeout(const Duration(seconds: 10));
      final ref = '$refPrefix${doc.id}';
      final decoded = decodeDataImage(trimmed);
      if (decoded != null) {
        _cacheBytes(ref, decoded);
      }
      return ref;
    } catch (e) {
      if (fallbackToInlineOnDenied &&
          e.toString().contains('permission-denied')) {
        return trimmed;
      }
      rethrow;
    }
  }

  /// Resolves `report_media:<id>` or `evidence:<id>` into raw bytes with LRU caching.
  Future<Uint8List?> loadMediaBytes(String rawRef) async {
    final trimmed = rawRef.trim();
    if (trimmed.isEmpty) return null;

    final cached = _memoryCache[trimmed];
    if (cached != null) return cached;

    if (trimmed.startsWith(FirestoreEvidenceStore.refPrefix)) {
      final bytes = await EvidenceUploadService().loadBytes(trimmed);
      if (bytes != null && bytes.isNotEmpty) {
        _cacheBytes(trimmed, bytes);
      }
      return bytes;
    }

    final mediaId = extractMediaDocId(trimmed);
    if (mediaId == null) return null;

    final snap = await firestoreDb.collection('report_media').doc(mediaId).get();
    if (!snap.exists) return null;

    final dataUrl = snap.data()?['dataUrl']?.toString() ?? '';
    final bytes = decodeDataImage(dataUrl);
    if (bytes != null && bytes.isNotEmpty) {
      _cacheBytes(trimmed, bytes);
    }
    return bytes;
  }
}
