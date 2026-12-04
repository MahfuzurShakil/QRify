import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:gal/gal.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Where an exported code goes.
enum ExportTarget { gallery, pdf, share, whatsapp, messenger }

/// Apps we can send to directly. Package names are fixed by the apps.
class ShareApp {
  static const whatsapp = 'com.whatsapp';
  static const whatsappBusiness = 'com.whatsapp.w4b';
  static const messenger = 'com.facebook.orca';
}

class ExportResult {
  final bool ok;
  final String message;
  const ExportResult(this.ok, this.message);
}

/// Saving, PDF and sharing for generated QR codes and barcodes.
class ExportService {
  static const _channel = MethodChannel('qrify/export');
  static const _labelKey = 'export_made_with_label';

  /// Longest side of a saved image, in pixels. 2400 px prints sharp up to
  /// about 20 cm at 300 dpi.
  static const hdPixels = 2400.0;

  static Future<bool> labelOn() async {
    final p = await SharedPreferences.getInstance();
    return p.getBool(_labelKey) ?? true;
  }

  static Future<void> setLabel(bool on) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_labelKey, on);
  }

  /// Which of WhatsApp / WhatsApp Business / Messenger are installed.
  static Future<Set<String>> installedApps() async {
    try {
      final list = await _channel.invokeListMethod<String>('installed');
      return {...?list};
    } catch (_) {
      return {};
    }
  }

  /// Renders [boundary] at print resolution with an opaque background and,
  /// if [label] is on, a small "Made with QRify" line under the code.
  static Future<Uint8List> renderPng(
    RenderRepaintBoundary boundary, {
    required Color bg,
    required Color fg,
    required bool label,
  }) async {
    final side = boundary.size.longestSide;
    final ratio = (hdPixels / (side == 0 ? 1 : side)).clamp(4.0, 14.0);
    final src = await boundary.toImage(pixelRatio: ratio);
    try {
      final w = src.width.toDouble(), h = src.height.toDouble();
      final fontSize = (w < h ? w : h) * 0.034;
      final extra = label ? fontSize * 2.2 : 0.0;

      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.drawRect(Rect.fromLTWH(0, 0, w, h + extra),
          Paint()..color = bg.withAlpha(255));
      canvas.drawImage(src, Offset.zero, Paint());

      if (label) {
        final tp = TextPainter(
          text: TextSpan(
            text: 'Made with QRify',
            style: TextStyle(
              fontSize: fontSize,
              fontWeight: FontWeight.w600,
              color: fg.withAlpha(150),
              letterSpacing: fontSize * 0.02,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        // The preview already has padding at the bottom, so pull the line
        // up into it a little.
        final y = h + (extra - tp.height) / 2 - fontSize * 0.6;
        tp.paint(canvas, Offset((w - tp.width) / 2, y));
      }

      final out = await recorder
          .endRecording()
          .toImage(w.round(), (h + extra).round());
      try {
        final data = await out.toByteData(format: ui.ImageByteFormat.png);
        return data!.buffer.asUint8List();
      } finally {
        out.dispose();
      }
    } finally {
      src.dispose();
    }
  }

  /// A4 page with the code centered at a print-friendly size: 110 mm wide
  /// for a QR code, 160 mm for a barcode. Written by hand (one page, one
  /// image) to avoid pulling a whole PDF library into the app.
  static Future<Uint8List> buildPdf(Uint8List png, {required bool wide}) async {
    final codec = await ui.instantiateImageCodec(png);
    final frame = await codec.getNextFrame();
    final img = frame.image;
    final w = img.width, h = img.height;
    final rgba = (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!
        .buffer
        .asUint8List();
    img.dispose();
    codec.dispose();

    // PDF images have no alpha here; the export is already opaque.
    final rgb = Uint8List(w * h * 3);
    for (var i = 0, j = 0; i < rgba.length; i += 4, j += 3) {
      rgb[j] = rgba[i];
      rgb[j + 1] = rgba[i + 1];
      rgb[j + 2] = rgba[i + 2];
    }
    final pixels = ZLibCodec(level: 6).encode(rgb);

    const mm = 72 / 25.4, pageW = 595.28, pageH = 841.89;
    final drawW = (wide ? 160 : 110) * mm;
    final drawH = drawW * h / w;
    final x = (pageW - drawW) / 2, y = (pageH - drawH) / 2;
    String f(double v) => v.toStringAsFixed(2);
    final content = 'q ${f(drawW)} 0 0 ${f(drawH)} ${f(x)} ${f(y)} cm /Im0 Do Q';

    final out = BytesBuilder();
    final offsets = <int>[];
    void raw(String t) => out.add(latin1.encode(t));
    void obj(String body, [List<int>? stream]) {
      offsets.add(out.length);
      raw('${offsets.length} 0 obj\n$body');
      if (stream != null) {
        raw('\nstream\n');
        out.add(stream);
        raw('\nendstream');
      }
      raw('\nendobj\n');
    }

    raw('%PDF-1.4\n%âãÏÓ\n');
    obj('<< /Type /Catalog /Pages 2 0 R >>');
    obj('<< /Type /Pages /Kids [3 0 R] /Count 1 >>');
    obj('<< /Type /Page /Parent 2 0 R /MediaBox [0 0 $pageW $pageH] '
        '/Resources << /XObject << /Im0 4 0 R >> >> /Contents 5 0 R >>');
    obj('<< /Type /XObject /Subtype /Image /Width $w /Height $h '
        '/ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /FlateDecode '
        '/Length ${pixels.length} >>', pixels);
    obj('<< /Length ${content.length} >>', latin1.encode(content));
    obj('<< /Title (QRify) /Creator (QRify) /Producer (QRify) >>');

    final xref = out.length;
    raw('xref\n0 ${offsets.length + 1}\n0000000000 65535 f \n');
    for (final o in offsets) {
      raw('${o.toString().padLeft(10, '0')} 00000 n \n');
    }
    raw('trailer\n<< /Size ${offsets.length + 1} /Root 1 0 R /Info 6 0 R >>\n'
        'startxref\n$xref\n%%EOF\n');
    return out.toBytes();
  }

  static Future<File> _temp(Uint8List bytes, String name) async {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$name');
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  /// Runs one export. [kind] is "QR code" or "Barcode", used in messages
  /// and file names. [wide] lays a barcode out wider on the PDF page.
  static Future<ExportResult> run({
    required RenderRepaintBoundary boundary,
    required ExportTarget target,
    required Color bg,
    required Color fg,
    required String kind,
    required bool wide,
    String? shareText,
  }) async {
    final label = await labelOn();
    final png = await renderPng(boundary, bg: bg, fg: fg, label: label);
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final base = kind == 'Barcode' ? 'barcode' : 'qrify';

    switch (target) {
      case ExportTarget.gallery:
        final file = await _temp(png, '${base}_$stamp.png');
        if (!await Gal.hasAccess() && !await Gal.requestAccess()) {
          return const ExportResult(false, 'Gallery permission denied');
        }
        await Gal.putImage(file.path, album: 'QRify');
        return ExportResult(true, '$kind saved to gallery (HD)');

      case ExportTarget.pdf:
        final pdf = await buildPdf(png, wide: wide);
        final file = await _temp(pdf, '${base}_$stamp.pdf');
        final saved = await _saveToDownloads(file, 'application/pdf');
        if (saved) return const ExportResult(true, 'PDF saved to Downloads/QRify');
        // Older Android: let the user pick where it goes.
        await Share.shareXFiles([XFile(file.path, mimeType: 'application/pdf')]);
        return const ExportResult(true, '');

      case ExportTarget.share:
        final file = await _temp(png, '${base}_share.png');
        await Share.shareXFiles([XFile(file.path, mimeType: 'image/png')],
            text: shareText);
        return const ExportResult(true, '');

      case ExportTarget.whatsapp:
      case ExportTarget.messenger:
        final file = await _temp(png, '${base}_share.png');
        final apps = await installedApps();
        final pkg = target == ExportTarget.messenger
            ? ShareApp.messenger
            : (apps.contains(ShareApp.whatsapp)
                ? ShareApp.whatsapp
                : ShareApp.whatsappBusiness);
        final sent = await _shareTo(pkg, file, 'image/png');
        if (sent) return const ExportResult(true, '');
        final name =
            target == ExportTarget.messenger ? 'Messenger' : 'WhatsApp';
        return ExportResult(false, '$name is not installed');
    }
  }

  static Future<bool> _shareTo(String pkg, File file, String mime) async {
    try {
      return await _channel.invokeMethod<bool>('shareTo', {
            'package': pkg,
            'path': file.path,
            'mime': mime,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> _saveToDownloads(File file, String mime) async {
    try {
      return await _channel.invokeMethod<bool>('saveToDownloads', {
            'path': file.path,
            'name': file.uri.pathSegments.last,
            'mime': mime,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }
}
