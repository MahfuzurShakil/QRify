import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qrify/services/export_service.dart';

void main() {
  testWidgets('buildPdf writes a one-page A4 PDF with the image', (t) async {
    await t.runAsync(() async {
      final rec = ui.PictureRecorder();
      final c = Canvas(rec);
      c.drawRect(const Rect.fromLTWH(0, 0, 300, 300), Paint()..color = Colors.white);
      c.drawRect(const Rect.fromLTWH(50, 50, 100, 100), Paint()..color = Colors.black);
      final img = await rec.endRecording().toImage(300, 300);
      final png = (await img.toByteData(format: ui.ImageByteFormat.png))!
          .buffer
          .asUint8List();

      final pdf = await ExportService.buildPdf(png, wide: false);
      final text = String.fromCharCodes(pdf.take(9));
      expect(text, '%PDF-1.4\n');
      final s = String.fromCharCodes(pdf);
      expect(s.contains('/Width 300 /Height 300'), isTrue);
      expect(s.trimRight().endsWith('%%EOF'), isTrue);
      final out = Platform.environment['QRIFY_PDF_OUT'];
      if (out != null) File(out).writeAsBytesSync(pdf);
    });
  });
}
