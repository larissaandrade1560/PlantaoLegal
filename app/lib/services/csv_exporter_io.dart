import 'dart:convert';
import 'dart:typed_data';

import 'package:printing/printing.dart';

Future<void> exportCsvFile({
  required String csvContent,
  required String filename,
}) async {
  final bytes = Uint8List.fromList(utf8.encode(csvContent));
  await Printing.sharePdf(bytes: bytes, filename: filename);
}
