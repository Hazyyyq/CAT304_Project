import 'package:flutter/services.dart';

import 'csv_export_service.dart';

Future<CsvExportResult> exportCsvPlatform({
  required String filename,
  required String csvContent,
}) async {
  await Clipboard.setData(ClipboardData(text: csvContent));
  return CsvExportResult(
    downloadedFile: false,
    message: 'CSV copied to clipboard ($filename)',
  );
}
