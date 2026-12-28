import 'package:flutter/foundation.dart'
    show TargetPlatform, debugPrint, defaultTargetPlatform;
import 'package:flutter/services.dart';

import 'csv_export_service.dart';

const MethodChannel _csvExportChannel = MethodChannel('xrempit/csv_export');

Future<CsvExportResult> exportCsvPlatform({
  required String filename,
  required String csvContent,
}) async {
  if (defaultTargetPlatform == TargetPlatform.android) {
    try {
      final saved = await _csvExportChannel.invokeMethod<bool>(
        'saveCsvToDownloads',
        {
          'filename': filename,
          'content': csvContent,
        },
      );
      if (saved == true) {
        return CsvExportResult(
          downloadedFile: true,
          message: 'Saved to Downloads/$filename',
        );
      }
    } catch (e) {
      debugPrint('CSV native save failed: $e');
    }
  }

  await Clipboard.setData(ClipboardData(text: csvContent));
  return CsvExportResult(
    downloadedFile: false,
    message: 'CSV copied to clipboard ($filename)',
  );
}
