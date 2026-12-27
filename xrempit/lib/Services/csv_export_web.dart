import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'csv_export_service.dart';

Future<CsvExportResult> exportCsvPlatform({
  required String filename,
  required String csvContent,
}) async {
  final blob = web.Blob(
    <JSAny>[csvContent.toJS].toJS,
    web.BlobPropertyBag(type: 'text/csv;charset=utf-8'),
  );
  final url = web.URL.createObjectURL(blob);
  final anchor = web.HTMLAnchorElement()
    ..href = url
    ..download = filename
    ..style.display = 'none';
  web.document.body?.appendChild(anchor);
  anchor.click();
  anchor.remove();
  web.URL.revokeObjectURL(url);

  return CsvExportResult(
    downloadedFile: true,
    message: 'Downloaded $filename',
  );
}
