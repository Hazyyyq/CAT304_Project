import 'csv_export_stub.dart'
    if (dart.library.js_interop) 'csv_export_web.dart' as impl;

class CsvExportResult {
  final bool downloadedFile;
  final String message;

  const CsvExportResult({
    required this.downloadedFile,
    required this.message,
  });
}

Future<CsvExportResult> exportCsvReport({
  required String filename,
  required String csvContent,
}) {
  return impl.exportCsvPlatform(filename: filename, csvContent: csvContent);
}
