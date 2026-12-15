import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'firestore_service.dart';
import 'report_media_service.dart';

String get defaultAiServerUrl {
  const configured = String.fromEnvironment('AI_SERVER_URL');
  if (configured.isNotEmpty) return configured;
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    return 'http://10.0.2.2:8000';
  }
  return 'http://127.0.0.1:8000';
}

class AiDetectionItem {
  final String className;
  final double confidence;

  const AiDetectionItem({
    required this.className,
    required this.confidence,
  });

  factory AiDetectionItem.fromJson(Map<String, dynamic> json) {
    return AiDetectionItem(
      className: json['className']?.toString() ?? '',
      confidence: (json['confidence'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class AiAnalysisResult {
  final List<String> violations;
  final List<AiDetectionItem> detections;
  final String annotatedImageDataUrl;

  const AiAnalysisResult({
    required this.violations,
    required this.detections,
    required this.annotatedImageDataUrl,
  });

  factory AiAnalysisResult.fromJson(Map<String, dynamic> json) {
    final rawViolations = json['violations'];
    final violations = rawViolations is Iterable
        ? rawViolations
            .map((e) => e?.toString().trim() ?? '')
            .where((e) => e.isNotEmpty)
            .toList()
        : const <String>[];

    final rawDetections = json['detections'];
    final detections = rawDetections is Iterable
        ? rawDetections
            .whereType<Map>()
            .map(
              (item) => AiDetectionItem.fromJson(
                Map<String, dynamic>.from(item),
              ),
            )
            .toList()
        : const <AiDetectionItem>[];

    return AiAnalysisResult(
      violations: violations,
      detections: detections,
      annotatedImageDataUrl:
          json['annotatedImageDataUrl']?.toString().trim() ?? '',
    );
  }
}

const Map<String, String> _directViolationLabels = {
  'without-helmet': 'No Helmet',
  'wheelie': 'Wheelie',
  'superman-stunt': 'Superman Stunt',
  'gathering': 'Illegal Gathering',
};

/// Maps detected YOLO class names into XRempit AI violation tags.
List<String> mapDetectionsToViolations(Iterable<String> detectedClasses) {
  final normalized = detectedClasses
      .map((c) => c.trim().toLowerCase())
      .where((c) => c.isNotEmpty)
      .toSet();

  final violations = <String>[];
  for (final entry in _directViolationLabels.entries) {
    if (normalized.contains(entry.key) && !violations.contains(entry.value)) {
      violations.add(entry.value);
    }
  }

  if (normalized.contains('motorcycle')) {
    if (!normalized.contains('side-mirror')) {
      violations.add('No Side Mirror');
    }
    if (!normalized.contains('license-plate')) {
      violations.add('No License Plate');
    }
  }

  return violations;
}

class AiDetectionService {
  final String baseUrl;
  final Duration timeout;

  AiDetectionService({
    String? baseUrl,
    this.timeout = const Duration(seconds: 30),
  }) : baseUrl = (baseUrl ?? defaultAiServerUrl).replaceFirst(RegExp(r'/+$'), '');

  static String detectMimeType(Uint8List bytes) {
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

  static String encodeBytesAsDataUrl(
    Uint8List bytes, {
    String? mimeType,
  }) {
    final resolvedMime = mimeType ?? detectMimeType(bytes);
    return 'data:$resolvedMime;base64,${base64Encode(bytes)}';
  }

  Future<AiAnalysisResult> analyzeImageBytes(
    Uint8List bytes, {
    double conf = 0.4,
    http.Client? client,
  }) {
    return _postAnalyze(
      {'imageBase64': base64Encode(bytes), 'conf': conf},
      client: client,
    );
  }

  Future<AiAnalysisResult> analyzeImageUrl(
    String imageUrl, {
    double conf = 0.4,
    http.Client? client,
  }) {
    return _postAnalyze(
      {'imageUrl': imageUrl.trim(), 'conf': conf},
      client: client,
    );
  }

  Future<AiAnalysisResult> _postAnalyze(
    Map<String, dynamic> payload, {
    http.Client? client,
  }) async {
    final httpClient = client ?? http.Client();
    final ownsClient = client == null;
    try {
      final response = await httpClient
          .post(
            Uri.parse('$baseUrl/analyze'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode(payload),
          )
          .timeout(timeout);

      final decoded = jsonDecode(response.body);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final msg = decoded is Map && decoded['error'] != null
            ? decoded['error'].toString()
            : 'AI server returned HTTP ${response.statusCode}';
        throw Exception(msg);
      }
      if (decoded is! Map) {
        throw Exception('Unexpected response format from AI server.');
      }

      return AiAnalysisResult.fromJson(Map<String, dynamic>.from(decoded));
    } finally {
      if (ownsClient) {
        httpClient.close();
      }
    }
  }

  Future<void> saveReportAiAnalysis({
    required String docId,
    required String imageURL,
    required List<String> aiViolations,
    String reportId = '',
  }) async {
    final updateData = <String, dynamic>{
      'aiViolations': aiViolations,
      'updatedAt': FieldValue.serverTimestamp(),
    };
    final trimmedImage = imageURL.trim();
    if (trimmedImage.isNotEmpty) {
      updateData['imageURL'] = await ReportMediaService().storeImageDataUrl(
        trimmedImage,
        reportId: reportId,
      );
    }
    await firestoreDb.collection('reports').doc(docId).update(updateData);
  }
}
