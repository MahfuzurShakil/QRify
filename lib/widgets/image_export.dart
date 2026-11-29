import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';

/// PNG export with an opaque background. Rounded preview corners are
/// transparent, and many galleries show transparency as black — which can
/// make a QR/barcode look inverted and fail to scan.
Future<ByteData?> opaquePng(ui.Image src, Color bg) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final w = src.width.toDouble(), h = src.height.toDouble();
  canvas.drawRect(
      Rect.fromLTWH(0, 0, w, h), Paint()..color = bg.withAlpha(255));
  canvas.drawImage(src, Offset.zero, Paint());
  final img = await recorder.endRecording().toImage(src.width, src.height);
  return img.toByteData(format: ui.ImageByteFormat.png);
}
