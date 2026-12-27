import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;

import 'firestore_service.dart';
import 'report_media_service.dart';

const String kGeminiConfigAssetPath = 'assets/dev/gemini_config.local.json';
const String kDefaultGeminiModel = 'gemini-3.5-flash-lite';
const String kGeminiApiBaseUrl =
    'https://generativelanguage.googleapis.com/v1beta/models';
const int kMaxImageBytes = 15 * 1024 * 1024;
const int kMaxAnnotatedDataUrlBase64Len = 600000;

/// Paste your deployed Hugging Face Spaces (or Cloud Run) YOLO server URL here
/// once live, e.g. 'https://your-name-xrempit-ai.hf.space'.
const String kDeployedYoloServerUrl = 'https://cat304-project.onrender.com';

String get defaultAiServerUrl {
  const configured = String.fromEnvironment('AI_SERVER_URL');
  if (configured.isNotEmpty) return configured;
  if (kDeployedYoloServerUrl.isNotEmpty) return kDeployedYoloServerUrl;
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    return 'http://10.0.2.2:8000';
  }
  return 'http://127.0.0.1:8000';
}

String get defaultGeminiApiKey => const String.fromEnvironment('GEMINI_API_KEY');

String get defaultGeminiModel => const String.fromEnvironment(
      'GEMINI_MODEL',
      defaultValue: kDefaultGeminiModel,
    );

typedef ImageAnnotator = Future<String> Function(
  Uint8List imageBytes,
  List<AiDetectionItem> detections,
);

const List<String> _supportedClasses = [
  'without-helmet',
  'with-helmet',
  'wheelie',
  'superman-stunt',
  'gathering',
  'motorcycle',
  'rider',
  'license-plate',
  'side-mirror',
];

const Map<String, Color> _boxColors = {
  'without-helmet': Color(0xFFE12D2D),
  'wheelie': Color(0xFFDC2323),
  'superman-stunt': Color(0xFFD21919),
  'gathering': Color(0xFFF58C00),
  'motorcycle': Color(0xFF2582EB),
  'rider': Color(0xFF28A0D2),
  'with-helmet': Color(0xFF059669),
  'license-plate': Color(0xFF28AF8C),
  'side-mirror': Color(0xFF3CB9A0),
};

const Map<String, String> _directViolationLabels = {
  'without-helmet': 'No Helmet',
  'wheelie': 'Wheelie',
  'superman-stunt': 'Superman Stunt',
  'gathering': 'Illegal Gathering',
};

const String _geminiPrompt = '''
Analyze this incident photo for Malaysian street racing / mat rempit traffic violations.
Detect ONLY objects belonging to these exact class names:
- without-helmet: motorcycle rider or pillion visibly not wearing a helmet
- with-helmet: motorcycle rider or pillion visibly wearing a helmet
- wheelie: motorcycle performing a wheelie (front wheel raised off the road)
- superman-stunt: rider lying flat across the motorcycle seat performing a superman stunt
- gathering: group/convoy of multiple motorcycles gathered together on the road
- motorcycle: any motorcycle visible in the scene
- rider: any person riding on a motorcycle
- license-plate: visible motorcycle license plate
- side-mirror: visible motorcycle side mirror

Return JSON matching the schema with a "detections" array. For each detection include:
- "className": one of the exact class names listed above
- "confidence": number from 0.0 to 1.0
- "box_2d": [ymin, xmin, ymax, xmax] normalized integer coordinates from 0 to 1000

Only include detections you are reasonably confident are present. Return {"detections": []} if none apply.
''';

/// Safely parses local Gemini config JSON (`apiKey` and optional `model`).
({String apiKey, String model}) parseGeminiConfigJson(String rawJson) {
  try {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map) {
      return (apiKey: '', model: '');
    }
    final apiKey = decoded['apiKey']?.toString().trim() ?? '';
    final model = decoded['model']?.toString().trim() ?? '';
    return (apiKey: apiKey, model: model);
  } catch (_) {
    return (apiKey: '', model: '');
  }
}

bool _isPlaceholderApiKey(String key) {
  final upper = key.trim().toUpperCase();
  return upper.isEmpty ||
      upper.contains('PASTE_YOUR_') ||
      upper.contains('YOUR_GEMINI_API_KEY');
}

/// Detects MIME type from image magic bytes, defaulting to `image/jpeg`.
String detectImageMimeType(Uint8List bytes) {
  if (bytes.length >= 8 &&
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
  if (bytes.length >= 4 &&
      bytes[0] == 0x47 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46 &&
      bytes[3] == 0x38) {
    return 'image/gif';
  }
  return 'image/jpeg';
}

List<double>? _parseBox2d(Object? raw) {
  if (raw is! List || raw.length != 4) return null;
  final values = <double>[];
  for (final item in raw) {
    final number = item is num ? item.toDouble() : double.tryParse('$item');
    if (number == null || number.isNaN || number.isInfinite) return null;
    values.add(number.clamp(0.0, 1000.0));
  }
  if (values[0] >= values[2] || values[1] >= values[3]) return null;
  return values;
}

class AiDetectionItem {
  final String className;
  final double confidence;
  final List<double>? box2d;

  const AiDetectionItem({
    required this.className,
    required this.confidence,
    this.box2d,
  });

  factory AiDetectionItem.fromJson(Map<String, dynamic> json) {
    return AiDetectionItem(
      className: json['className']?.toString().trim() ?? '',
      confidence: (json['confidence'] as num?)?.toDouble() ?? 0.0,
      box2d: _parseBox2d(json['box_2d'] ?? json['box2d']),
    );
  }
}

class AiAnalysisResult {
  final List<String> violations;
  final List<AiDetectionItem> detections;
  final String annotatedImageDataUrl;
  final String provider;

  const AiAnalysisResult({
    required this.violations,
    required this.detections,
    required this.annotatedImageDataUrl,
    this.provider = 'yolo',
  });

  factory AiAnalysisResult.fromJson(
    Map<String, dynamic> json, {
    String provider = 'yolo',
  }) {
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
      provider: provider,
    );
  }
}

/// Maps detected violation class names into XRempit AI violation tags.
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

String _stripCodeFences(String text) {
  final trimmed = text.trim();
  if (!trimmed.startsWith('```')) return trimmed;
  final firstNewline = trimmed.indexOf('\n');
  if (firstNewline == -1) return trimmed;
  var inner = trimmed.substring(firstNewline + 1);
  if (inner.endsWith('```')) {
    inner = inner.substring(0, inner.length - 3);
  }
  return inner.trim();
}

String _fallbackDataUrl(Uint8List imageBytes) {
  final b64 = base64Encode(imageBytes);
  if (b64.length > kMaxAnnotatedDataUrlBase64Len) return '';
  return 'data:${detectImageMimeType(imageBytes)};base64,$b64';
}

/// Draws Gemini bounding boxes and confidence labels onto [imageBytes] and
/// returns a base64 data URL sized to fit inside Firestore document limits.
Future<String> annotateImageWithBoxes(
  Uint8List imageBytes,
  List<AiDetectionItem> detections,
) async {
  final drawable = detections
      .where((d) => d.box2d != null && d.box2d!.length == 4)
      .toList();

  if (drawable.isEmpty) {
    final originalB64 = base64Encode(imageBytes);
    if (originalB64.length <= kMaxAnnotatedDataUrlBase64Len) {
      return AiDetectionService.encodeBytesAsDataUrl(
        imageBytes,
        mimeType: detectImageMimeType(imageBytes),
      );
    }
  }

  ui.Codec? codec;
  ui.Image? srcImage;
  try {
    codec = await ui.instantiateImageCodec(imageBytes);
    final frame = await codec.getNextFrame();
    srcImage = frame.image;

    final srcW = srcImage.width.toDouble();
    final srcH = srcImage.height.toDouble();
    final longest = math.max(srcW, srcH);
    const targetDims = [640, 520, 420, 340];

    for (final targetMaxDim in targetDims) {
      final scale = longest > targetMaxDim ? targetMaxDim / longest : 1.0;
      final canvasW = math.max(1, (srcW * scale).round());
      final canvasH = math.max(1, (srcH * scale).round());
      final cw = canvasW.toDouble();
      final ch = canvasH.toDouble();

      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, cw, ch));

      canvas.drawImageRect(
        srcImage,
        Rect.fromLTWH(0, 0, srcW, srcH),
        Rect.fromLTWH(0, 0, cw, ch),
        Paint()..filterQuality = FilterQuality.medium,
      );

      final placedLabels = <Rect>[];
      for (final det in drawable) {
        final box = det.box2d!;
        final top = (box[0] / 1000.0 * ch).clamp(0.0, ch);
        final left = (box[1] / 1000.0 * cw).clamp(0.0, cw);
        final bottom = (box[2] / 1000.0 * ch).clamp(0.0, ch);
        final right = (box[3] / 1000.0 * cw).clamp(0.0, cw);
        if (right <= left || bottom <= top) continue;

        final color =
            _boxColors[det.className.toLowerCase()] ?? const Color(0xFF3B82F6);

        canvas.drawRect(
          Rect.fromLTRB(left, top, right, bottom),
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5,
        );

        final pct = (det.confidence * 100).round();
        final labelText = '${det.className} $pct%';
        final painter = TextPainter(
          text: TextSpan(
            text: labelText,
            style: const TextStyle(
              color: Color(0xFFFFFFFF),
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
          textDirection: TextDirection.ltr,
          maxLines: 1,
        )..layout();

        const padX = 5.0;
        const padY = 2.5;
        final badgeW = painter.width + padX * 2;
        final badgeH = painter.height + padY * 2;
        final labelX = left.clamp(0.0, math.max(0.0, cw - badgeW)).toDouble();
        var labelY = top >= badgeH ? top - badgeH : top;
        labelY = labelY.clamp(0.0, math.max(0.0, ch - badgeH)).toDouble();

        var candidate = Rect.fromLTWH(labelX, labelY, badgeW, badgeH);
        while (placedLabels.any((prev) => prev.overlaps(candidate))) {
          final nextY = labelY + badgeH + 1;
          if (nextY + badgeH > ch) break;
          labelY = nextY;
          candidate = Rect.fromLTWH(labelX, labelY, badgeW, badgeH);
        }
        placedLabels.add(candidate);

        canvas.drawRect(candidate, Paint()..color = color);
        painter.paint(canvas, Offset(candidate.left + padX, candidate.top + padY));
        painter.dispose();
      }

      final picture = recorder.endRecording();
      ui.Image? rendered;
      try {
        rendered = await picture.toImage(canvasW, canvasH);
        picture.dispose();
        final byteData =
            await rendered.toByteData(format: ui.ImageByteFormat.png);
        if (byteData != null) {
          final b64 = base64Encode(byteData.buffer.asUint8List());
          if (b64.length <= kMaxAnnotatedDataUrlBase64Len ||
              targetMaxDim == targetDims.last) {
            return 'data:image/png;base64,$b64';
          }
        }
      } finally {
        rendered?.dispose();
      }
    }

    return _fallbackDataUrl(imageBytes);
  } catch (e) {
    debugPrint('Bounding box annotation failed, falling back to original: $e');
    return _fallbackDataUrl(imageBytes);
  } finally {
    srcImage?.dispose();
    codec?.dispose();
  }
}

class AiDetectionService {
  final String baseUrl;
  final bool enableGeminiFallback;
  final Duration yoloTimeout;
  final Duration timeout;
  final String? _apiKeyOverride;
  final String? _modelOverride;
  final ImageAnnotator _annotator;
  final Future<String> Function(String path) _assetLoader;

  AiDetectionService({
    String? baseUrl,
    this.enableGeminiFallback = true,
    this.yoloTimeout = const Duration(seconds: 75),
    this.timeout = const Duration(seconds: 45),
    String? apiKey,
    String? model,
    ImageAnnotator? annotator,
    Future<String> Function(String path)? assetLoader,
  })  : baseUrl = (baseUrl ?? defaultAiServerUrl).replaceFirst(RegExp(r'/+$'), ''),
        _apiKeyOverride = apiKey,
        _modelOverride = model,
        _annotator = annotator ?? annotateImageWithBoxes,
        _assetLoader = assetLoader ?? rootBundle.loadString;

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

  Future<({String apiKey, String model})> _resolveConfig() async {
    var apiKey = _apiKeyOverride?.trim() ?? '';
    var model = _modelOverride?.trim() ?? '';

    const envModel = String.fromEnvironment('GEMINI_MODEL');
    if (model.isEmpty && envModel.isNotEmpty) {
      model = envModel;
    }

    if (_isPlaceholderApiKey(apiKey)) {
      final envKey = defaultGeminiApiKey.trim();
      if (!_isPlaceholderApiKey(envKey)) {
        apiKey = envKey;
      }
    }

    if (_isPlaceholderApiKey(apiKey) || model.isEmpty) {
      try {
        final rawConfig = await _assetLoader(kGeminiConfigAssetPath);
        final parsed = parseGeminiConfigJson(rawConfig);
        if (_isPlaceholderApiKey(apiKey) &&
            !_isPlaceholderApiKey(parsed.apiKey)) {
          apiKey = parsed.apiKey;
        }
        if (model.isEmpty && parsed.model.isNotEmpty) {
          model = parsed.model;
        }
      } catch (_) {
        // Missing local config file is expected when using --dart-define.
      }
    }

    if (_isPlaceholderApiKey(apiKey)) {
      throw Exception(
        'Gemini API key not configured. Pass --dart-define=GEMINI_API_KEY=... '
        'or create $kGeminiConfigAssetPath.',
      );
    }

    return (
      apiKey: apiKey,
      model: model.isNotEmpty ? model : kDefaultGeminiModel,
    );
  }

  Future<AiAnalysisResult> _postYoloAnalyze(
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
          .timeout(yoloTimeout);

      final decoded = jsonDecode(response.body);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final msg = decoded is Map && decoded['error'] != null
            ? decoded['error'].toString()
            : 'YOLO AI server returned HTTP ${response.statusCode}';
        throw Exception(msg);
      }
      if (decoded is! Map) {
        throw Exception('Unexpected response format from YOLO AI server.');
      }

      return AiAnalysisResult.fromJson(
        Map<String, dynamic>.from(decoded),
        provider: 'yolo',
      );
    } finally {
      if (ownsClient) {
        httpClient.close();
      }
    }
  }

  Future<AiAnalysisResult> analyzeImageBytes(
    Uint8List bytes, {
    double conf = 0.4,
    http.Client? client,
  }) async {
    if (bytes.isEmpty) {
      throw Exception('Image data is empty.');
    }
    if (bytes.length > kMaxImageBytes) {
      throw Exception('Image exceeds 15 MB limit.');
    }

    final clampedConf = conf.clamp(0.05, 0.95);
    try {
      return await _postYoloAnalyze(
        {'imageBase64': base64Encode(bytes), 'conf': clampedConf},
        client: client,
      );
    } catch (yoloError) {
      if (!enableGeminiFallback) rethrow;
      debugPrint(
        'YOLO server unavailable ($baseUrl), falling back to Gemini: $yoloError',
      );
      try {
        return await _analyzeImageBytesWithGemini(
          bytes,
          conf: clampedConf,
          client: client,
        );
      } catch (geminiError) {
        throw Exception(
          'YOLO server error ($yoloError); Gemini fallback error ($geminiError)',
        );
      }
    }
  }

  Future<AiAnalysisResult> _analyzeImageBytesWithGemini(
    Uint8List bytes, {
    required double conf,
    http.Client? client,
  }) async {
    final config = await _resolveConfig();
    final mimeType = detectImageMimeType(bytes);

    final requestBody = <String, dynamic>{
      'contents': [
        {
          'parts': [
            {'text': _geminiPrompt},
            {
              'inline_data': {
                'mime_type': mimeType,
                'data': base64Encode(bytes),
              },
            },
          ],
        },
      ],
      'generationConfig': {
        'temperature': 0.1,
        'responseMimeType': 'application/json',
        'responseSchema': {
          'type': 'OBJECT',
          'properties': {
            'detections': {
              'type': 'ARRAY',
              'items': {
                'type': 'OBJECT',
                'properties': {
                  'className': {
                    'type': 'STRING',
                    'enum': _supportedClasses,
                  },
                  'confidence': {'type': 'NUMBER'},
                  'box_2d': {
                    'type': 'ARRAY',
                    'items': {'type': 'INTEGER'},
                  },
                },
                'required': ['className', 'confidence', 'box_2d'],
              },
            },
          },
          'required': ['detections'],
        },
      },
    };

    final httpClient = client ?? http.Client();
    final ownsClient = client == null;
    try {
      final response = await httpClient
          .post(
            Uri.parse('$kGeminiApiBaseUrl/${config.model}:generateContent'),
            headers: {
              'Content-Type': 'application/json',
              'x-goog-api-key': config.apiKey,
            },
            body: jsonEncode(requestBody),
          )
          .timeout(timeout);

      final decoded = jsonDecode(response.body);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final errorObj = decoded is Map ? decoded['error'] : null;
        final msg = errorObj is Map && errorObj['message'] != null
            ? errorObj['message'].toString()
            : 'Gemini API returned HTTP ${response.statusCode}';
        throw Exception(msg);
      }
      if (decoded is! Map) {
        throw Exception('Unexpected response format from Gemini API.');
      }

      final detections = _parseGeminiDetections(decoded, conf);
      final violations =
          mapDetectionsToViolations(detections.map((d) => d.className));
      final annotatedImageDataUrl = await _annotator(bytes, detections);

      return AiAnalysisResult(
        violations: violations,
        detections: detections,
        annotatedImageDataUrl: annotatedImageDataUrl,
        provider: 'gemini',
      );
    } finally {
      if (ownsClient) {
        httpClient.close();
      }
    }
  }

  List<AiDetectionItem> _parseGeminiDetections(
    Map<dynamic, dynamic> response,
    double minConfidence,
  ) {
    final candidates = response['candidates'];
    if (candidates is! List || candidates.isEmpty) {
      throw Exception('Gemini API returned no candidates.');
    }
    final firstCandidate = candidates.first;
    final content = firstCandidate is Map ? firstCandidate['content'] : null;
    final parts = content is Map ? content['parts'] : null;
    if (parts is! List || parts.isEmpty) {
      return const [];
    }

    String rawText = '';
    for (final part in parts) {
      if (part is Map && part['text'] is String) {
        final chunk = (part['text'] as String).trim();
        if (chunk.isNotEmpty) {
          rawText = chunk;
        }
      }
    }
    if (rawText.isEmpty) return const [];

    final parsedJson = jsonDecode(_stripCodeFences(rawText));
    if (parsedJson is! Map) {
      throw Exception('Gemini detection payload is not a JSON object.');
    }

    final rawDetections = parsedJson['detections'];
    if (rawDetections is! Iterable) return const [];

    final results = <AiDetectionItem>[];
    for (final item in rawDetections) {
      if (item is! Map) continue;
      final det = AiDetectionItem.fromJson(Map<String, dynamic>.from(item));
      if (det.className.isEmpty || det.confidence < minConfidence) continue;
      results.add(det);
    }
    return results;
  }

  Future<AiAnalysisResult> analyzeImageUrl(
    String imageUrl, {
    double conf = 0.4,
    http.Client? client,
  }) async {
    final trimmed = imageUrl.trim();
    if (trimmed.isEmpty) {
      throw Exception('Image URL is empty.');
    }
    final clampedConf = conf.clamp(0.05, 0.95);
    try {
      return await _postYoloAnalyze(
        {'imageUrl': trimmed, 'conf': clampedConf},
        client: client,
      );
    } catch (yoloError) {
      if (!enableGeminiFallback) rethrow;
      debugPrint(
        'YOLO server unavailable ($baseUrl), falling back to Gemini: $yoloError',
      );
      try {
        return await _analyzeImageUrlWithGemini(
          trimmed,
          conf: clampedConf,
          client: client,
        );
      } catch (geminiError) {
        throw Exception(
          'YOLO server error ($yoloError); Gemini fallback error ($geminiError)',
        );
      }
    }
  }

  Future<AiAnalysisResult> _analyzeImageUrlWithGemini(
    String trimmed, {
    required double conf,
    http.Client? client,
  }) async {
    if (trimmed.startsWith('data:image/')) {
      final commaIdx = trimmed.indexOf(';base64,');
      if (commaIdx == -1) {
        throw Exception('Invalid base64 image data URL.');
      }
      final b64 = trimmed.substring(commaIdx + ';base64,'.length).trim();
      final bytes = base64Decode(b64);
      return _analyzeImageBytesWithGemini(bytes, conf: conf, client: client);
    }

    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      final httpClient = client ?? http.Client();
      final ownsClient = client == null;
      try {
        final response = await httpClient
            .get(Uri.parse(trimmed))
            .timeout(timeout);
        if (response.statusCode < 200 || response.statusCode >= 300) {
          throw Exception(
            'Failed to fetch image (HTTP ${response.statusCode}).',
          );
        }
        if (response.bodyBytes.length > kMaxImageBytes) {
          throw Exception('Remote image exceeds 15 MB limit.');
        }
        return await _analyzeImageBytesWithGemini(
          response.bodyBytes,
          conf: conf,
          client: httpClient,
        );
      } finally {
        if (ownsClient) {
          httpClient.close();
        }
      }
    }

    throw Exception('Unsupported imageUrl scheme.');
  }

  Future<void> saveReportAiAnalysis({
    required String docId,
    required String scannedImageURL,
    required List<String> aiViolations,
    String reportId = '',
    String originalImageURLIfMissing = '',
  }) async {
    final mediaService = ReportMediaService();
    final updateData = <String, dynamic>{
      'aiViolations': aiViolations,
      'updatedAt': FieldValue.serverTimestamp(),
    };
    final trimmedScanned = scannedImageURL.trim();
    if (trimmedScanned.isNotEmpty) {
      final compactedScanned =
          await ReportMediaService.compactDataUrlForFirestore(trimmedScanned);
      updateData['scannedImageURL'] = await mediaService.storeImageDataUrl(
        compactedScanned,
        reportId: reportId,
        maxInlineLength: ReportMediaService.inlineDualImageMaxDataUrlLength,
      );
    }
    final trimmedOriginal = originalImageURLIfMissing.trim();
    if (trimmedOriginal.isNotEmpty) {
      final compactedOriginal =
          await ReportMediaService.compactDataUrlForFirestore(trimmedOriginal);
      updateData['imageURL'] = await mediaService.storeImageDataUrl(
        compactedOriginal,
        reportId: reportId,
        maxInlineLength: ReportMediaService.inlineDualImageMaxDataUrlLength,
      );
    }
    await firestoreDb.collection('reports').doc(docId).update(updateData);
  }
}
