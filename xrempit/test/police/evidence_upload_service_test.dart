import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:xrempit/Services/evidence_upload_service.dart';

class InMemoryEvidenceStore implements EvidenceStorageStore {
  final Map<String, Uint8List> _items = {};
  int saveCalls = 0;

  @override
  Future<String> saveEvidence({
    required String reportDocId,
    required EvidenceItem item,
  }) async {
    final ref = 'evidence:mem-${++saveCalls}';
    _items[ref] = item.bytes;
    return ref;
  }

  @override
  Future<Uint8List?> loadEvidenceBytes(String evidenceRef) async {
    return _items[evidenceRef];
  }
}

void main() {
  test(
      'uploadAll rejects empty reportDocId, empty bytes, or oversized (>5 MB) image before storing',
      () async {
    final store = InMemoryEvidenceStore();
    final service = EvidenceUploadService(store: store);

    final oversized = EvidenceItem(
      name: 'huge.jpg',
      bytes: Uint8List(EvidenceUploadService.maxImageBytes + 1),
    );

    await expectLater(
      service.uploadAll(reportDocId: 'doc-1', items: [oversized]),
      throwsArgumentError,
    );
    await expectLater(
      service.uploadAll(
        reportDocId: 'doc-1',
        items: [EvidenceItem(name: 'empty.jpg', bytes: Uint8List(0))],
      ),
      throwsArgumentError,
    );
    await expectLater(
      service.uploadAll(
        reportDocId: '',
        items: [
          EvidenceItem(name: 'ok.jpg', bytes: Uint8List.fromList([1, 2])),
        ],
      ),
      throwsArgumentError,
    );

    // Valid first item + oversized second item must write nothing (no orphans)
    await expectLater(
      service.uploadAll(
        reportDocId: 'doc-1',
        items: [
          EvidenceItem(name: 'ok.jpg', bytes: Uint8List.fromList([1, 2, 3])),
          oversized,
        ],
      ),
      throwsArgumentError,
    );
    expect(store.saveCalls, 0);
  });

  test('uploadAll stores valid images and loadBytes round-trips bytes',
      () async {
    final store = InMemoryEvidenceStore();
    final service = EvidenceUploadService(store: store);
    final payload = Uint8List.fromList([10, 20, 30, 40]);

    final refs = await service.uploadAll(
      reportDocId: 'doc-99',
      items: [EvidenceItem(name: 'roadblock.jpg', bytes: payload)],
    );

    expect(refs, ['evidence:mem-1']);
    expect(await service.loadBytes(refs.single), payload);
    expect(await service.loadBytes('evidence:missing'), isNull);
  });

  test('FirebaseStorageEvidenceStore.buildStoragePath sanitizes docId and filename',
      () {
    final path = FirebaseStorageEvidenceStore.buildStoragePath(
      reportDocId: 'doc/123',
      fileName: 'road block photo.jpg',
      timestampMs: 1700000000000,
    );
    expect(path, 'police_evidence/doc_123/1700000000000_road_block_photo.jpg');
  });
}
