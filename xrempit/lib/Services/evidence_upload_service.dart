import 'dart:typed_data';

import 'package:firebase_storage/firebase_storage.dart';

class EvidenceItem {
  final String name;
  final Uint8List bytes;
  final String mimeType;

  const EvidenceItem({
    required this.name,
    required this.bytes,
    this.mimeType = 'image/jpeg',
  });
}

abstract class EvidenceStorageStore {
  Future<String> saveEvidence({
    required String reportDocId,
    required EvidenceItem item,
  });

  Future<Uint8List?> loadEvidenceBytes(String evidenceRef);
}

class FirebaseStorageEvidenceStore implements EvidenceStorageStore {
  static String buildStoragePath({
    required String reportDocId,
    required String fileName,
    int? timestampMs,
  }) {
    final safeDocId =
        reportDocId.trim().replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    final cleanedName = fileName
        .trim()
        .replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final safeName = cleanedName.isEmpty ? 'evidence.jpg' : cleanedName;
    final ts = timestampMs ?? DateTime.now().millisecondsSinceEpoch;
    return 'police_evidence/$safeDocId/${ts}_$safeName';
  }

  @override
  Future<String> saveEvidence({
    required String reportDocId,
    required EvidenceItem item,
  }) async {
    final path = buildStoragePath(
      reportDocId: reportDocId,
      fileName: item.name,
    );
    final ref = FirebaseStorage.instance.ref(path);
    await ref
        .putData(item.bytes, SettableMetadata(contentType: item.mimeType))
        .timeout(const Duration(seconds: 30));
    return ref.getDownloadURL().timeout(const Duration(seconds: 15));
  }

  @override
  Future<Uint8List?> loadEvidenceBytes(String evidenceRef) async {
    final trimmed = evidenceRef.trim();
    if (!trimmed.startsWith('http://') && !trimmed.startsWith('https://')) {
      return null;
    }
    try {
      return await FirebaseStorage.instance
          .refFromURL(trimmed)
          .getData(EvidenceUploadService.maxImageBytes)
          .timeout(const Duration(seconds: 20));
    } catch (_) {
      return null;
    }
  }
}

class EvidenceUploadService {
  static const int maxImageBytes = 5 * 1024 * 1024;

  final EvidenceStorageStore _store;

  EvidenceUploadService({EvidenceStorageStore? store})
      : _store = store ?? FirebaseStorageEvidenceStore();

  String? validateItem(EvidenceItem item) {
    if (item.bytes.isEmpty) return 'Evidence image is empty.';
    if (item.bytes.length > maxImageBytes) {
      return 'Evidence image "${item.name}" is too large (max 5 MB).';
    }
    return null;
  }

  Future<List<String>> uploadAll({
    required String reportDocId,
    required List<EvidenceItem> items,
  }) async {
    final cleanDocId = reportDocId.trim();
    if (cleanDocId.isEmpty) {
      throw ArgumentError('Report document ID is required for evidence upload.');
    }

    for (final item in items) {
      final error = validateItem(item);
      if (error != null) throw ArgumentError(error);
    }

    final refs = <String>[];
    for (final item in items) {
      refs.add(await _store.saveEvidence(reportDocId: cleanDocId, item: item));
    }
    return refs;
  }

  Future<Uint8List?> loadBytes(String evidenceRef) {
    return _store.loadEvidenceBytes(evidenceRef.trim());
  }
}
