import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:image_picker/image_picker.dart';
import '../theme/app_theme.dart';

// ─── Logo in the middle of a QR code ─────────────────────────────────────────

/// Crops the empty border (transparent or same color as the corners) around
/// an uploaded logo, so any picture fills the logo area as much as possible.
/// Returns the original bytes if nothing useful can be trimmed.
Future<Uint8List> trimLogo(Uint8List src) async {
  try {
    final codec = await ui.instantiateImageCodec(src);
    final img = (await codec.getNextFrame()).image;
    final w = img.width, h = img.height;
    final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (data == null || w < 8 || h < 8) return src;
    final px = data.buffer.asUint8List();
    final r0 = px[0], g0 = px[1], b0 = px[2], a0 = px[3];
    bool empty(int i) {
      final a = px[i + 3];
      if (a < 16) return true; // transparent
      if (a0 < 16) return false;
      return (px[i] - r0).abs() + (px[i + 1] - g0).abs() + (px[i + 2] - b0).abs() < 36;
    }

    var minX = w, minY = h, maxX = -1, maxY = -1;
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        if (!empty((y * w + x) * 4)) {
          if (x < minX) minX = x;
          if (x > maxX) maxX = x;
          if (y < minY) minY = y;
          if (y > maxY) maxY = y;
        }
      }
    }
    if (maxX < 0) return src; // blank image
    // Keep a small breathing margin around the artwork
    final cw = maxX - minX + 1, ch = maxY - minY + 1;
    final mg = (0.04 * (cw > ch ? cw : ch)).round();
    final l = (minX - mg).clamp(0, w), t = (minY - mg).clamp(0, h);
    final r = (maxX + 1 + mg).clamp(0, w), b = (maxY + 1 + mg).clamp(0, h);
    if (r - l > w * 0.95 && b - t > h * 0.95) return src; // nothing to trim
    final rec = ui.PictureRecorder();
    Canvas(rec).drawImageRect(
        img,
        Rect.fromLTRB(l.toDouble(), t.toDouble(), r.toDouble(), b.toDouble()),
        Rect.fromLTWH(0, 0, (r - l).toDouble(), (b - t).toDouble()),
        Paint()..filterQuality = FilterQuality.high);
    final out = await rec.endRecording().toImage(r - l, b - t);
    final png = await out.toByteData(format: ui.ImageByteFormat.png);
    return png?.buffer.asUint8List() ?? src;
  } catch (_) {
    return src;
  }
}

enum LogoShape { circle, rounded, square }

class QrLogo {
  final Uint8List? bytes; // user's own photo/logo
  final IconData? icon; // or a ready-made icon
  final LogoShape shape;

  /// Logo width as a fraction of the QR. H error correction recovers ~30%
  /// of the code, so up to [maxFraction] stays scannable.
  final double fraction;

  static const minFraction = 0.14;
  static const maxFraction = 0.30;

  const QrLogo({
    this.bytes,
    this.icon,
    this.shape = LogoShape.rounded,
    this.fraction = 0.22,
  });

  bool get isEmpty => bytes == null && icon == null;

  QrLogo copyWith({
    Uint8List? bytes,
    IconData? icon,
    LogoShape? shape,
    double? fraction,
    bool clearImage = false,
  }) =>
      QrLogo(
        bytes: clearImage ? bytes : (bytes ?? this.bytes),
        icon: clearImage ? icon : (icon ?? this.icon),
        shape: shape ?? this.shape,
        fraction: fraction ?? this.fraction,
      );
}

/// Logo integrated into the QR: the modules behind it are cleared on whole
/// grid cells (so edges line up with the code), then the logo sits inside.
class QrLogoOverlay extends StatelessWidget {
  final QrLogo logo;
  final double qrSize; // drawn QR size (no inner padding)
  final int moduleCount;
  final Color fg;
  final Color bg;
  const QrLogoOverlay(
      {super.key,
      required this.logo,
      required this.qrSize,
      required this.moduleCount,
      required this.fg,
      required this.bg});

  BorderRadius _radius(double s, double m) => switch (logo.shape) {
        LogoShape.circle => BorderRadius.circular(s),
        LogoShape.rounded => BorderRadius.circular(s * 0.22),
        LogoShape.square => BorderRadius.circular(m * 0.35),
      };

  @override
  Widget build(BuildContext context) {
    final n = moduleCount;
    final m = qrSize / n; // one module in pixels
    // Whole modules, centered on the grid ((n - k) must be even)
    var k = (logo.fraction * n).round().clamp(3, n - 14);
    if ((n - k).isOdd) k += 1;
    final cut = k * m;
    final inset = m * 0.6;
    final inner = cut - inset * 2;

    // Keep the picture inside the shape's safe area so the clip never cuts
    // it: a circle only fully contains the square of side d/√2 (~0.71).
    final pad = switch (logo.shape) {
      LogoShape.circle => inner * 0.15,
      LogoShape.rounded => inner * 0.07,
      LogoShape.square => 0.0,
    };
    final content = logo.bytes != null
        ? Container(
            width: inner,
            height: inner,
            color: bg,
            alignment: Alignment.center,
            padding: EdgeInsets.all(pad),
            // contain: wide/tall logos are never cropped
            child: Image.memory(logo.bytes!,
                fit: BoxFit.contain, gaplessPlayback: true),
          )
        : Container(
            width: inner,
            height: inner,
            color: fg,
            child: Icon(logo.icon, color: bg, size: inner * 0.58),
          );

    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      width: cut,
      height: cut,
      padding: EdgeInsets.all(inset),
      decoration: BoxDecoration(
        color: bg, // clears the modules behind the logo
        borderRadius: _radius(cut, m),
      ),
      child: ClipRRect(borderRadius: _radius(inner, m), child: content),
    );
  }
}

/// Controls: add/change/remove logo, ready-made icons, size, shape, frame.
class QRLogoPanel extends StatelessWidget {
  final QrLogo logo;
  final ValueChanged<QrLogo> onChange;
  const QRLogoPanel({super.key, required this.logo, required this.onChange});

  static const presetIcons = <IconData>[
    Icons.storefront_rounded,
    Icons.wifi_rounded,
    Icons.call_rounded,
    Icons.mail_rounded,
    Icons.favorite_rounded,
    Icons.restaurant_rounded,
    Icons.local_cafe_rounded,
    Icons.shopping_bag_rounded,
    Icons.language_rounded,
    Icons.star_rounded,
  ];

  Future<void> _pickImage(BuildContext context) async {
    HapticFeedback.selectionClick();
    try {
      final x = await ImagePicker().pickImage(
          source: ImageSource.gallery, maxWidth: 1024, maxHeight: 1024);
      if (x == null) return;
      final bytes = await trimLogo(await x.readAsBytes());
      onChange(logo.copyWith(bytes: bytes, clearImage: true));
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Could not open the photo. Please try again.')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Expanded(
            child: Text('Add your logo or pick an icon',
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: context.txtSecondary)),
          ),
          if (!logo.isEmpty)
            GestureDetector(
              onTap: () {
                HapticFeedback.lightImpact();
                onChange(logo.copyWith(clearImage: true));
              },
              child: const Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.close_rounded, size: 16, color: AppColors.error),
                SizedBox(width: 3),
                Text('Remove',
                    style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.error)),
              ]),
            ),
        ]),
        const SizedBox(height: 10),
        // Upload tile + ready-made icons
        SizedBox(
          height: 52,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              _UploadTile(
                bytes: logo.bytes,
                onTap: () => _pickImage(context),
              ),
              Container(
                width: 1,
                margin: const EdgeInsets.fromLTRB(2, 12, 12, 12),
                color: context.borderColor,
              ),
              for (final ic in presetIcons)
                _IconTile(
                  icon: ic,
                  selected: logo.bytes == null && logo.icon == ic,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onChange(logo.copyWith(icon: ic, clearImage: true));
                  },
                ),
            ],
          ),
        ),
        // Style options only when a logo is set
        AnimatedSize(
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
          child: logo.isEmpty
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Column(children: [
                    _SizeSlider(
                      value: logo.fraction,
                      onChanged: (v) => onChange(logo.copyWith(fraction: v)),
                    ),
                    const SizedBox(height: 12),
                    _OptionRow<LogoShape>(
                      label: 'Shape',
                      value: logo.shape,
                      options: const {
                        LogoShape.circle: 'Circle',
                        LogoShape.rounded: 'Rounded',
                        LogoShape.square: 'Square',
                      },
                      onChanged: (v) => onChange(logo.copyWith(shape: v)),
                    ),
                    const SizedBox(height: 12),
                    Row(children: [
                      const Icon(Icons.verified_rounded,
                          size: 15, color: AppColors.primary),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          logo.fraction > 0.27
                              ? 'Large logo: still scannable, may take a moment on older phones.'
                              : 'Built-in error correction keeps it scannable.',
                          style:
                              TextStyle(fontSize: 12, color: context.txtMuted),
                        ),
                      ),
                    ]),
                  ]).animate().fadeIn(duration: 250.ms),
                ),
        ),
      ],
    );
  }
}

class _UploadTile extends StatelessWidget {
  final Uint8List? bytes;
  final VoidCallback onTap;
  const _UploadTile({required this.bytes, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final has = bytes != null;
    return Padding(
      padding: const EdgeInsets.only(right: 10),
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          height: 52,
          padding: EdgeInsets.only(left: has ? 4 : 12, right: 14),
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(alpha: has ? 0.14 : 0.08),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: AppColors.primary.withValues(alpha: has ? 0.9 : 0.35),
              width: has ? 2 : 1,
            ),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (has)
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.memory(bytes!,
                    width: 40, height: 40, fit: BoxFit.contain),
              )
            else
              const Icon(Icons.file_upload_outlined,
                  color: AppColors.primary, size: 20),
            const SizedBox(width: 8),
            Text(has ? 'Change' : 'Your logo',
                style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary)),
          ]),
        ),
      ),
    );
  }
}

class _IconTile extends StatelessWidget {
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  const _IconTile(
      {required this.icon, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 10),
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            color: selected
                ? AppColors.primary.withValues(alpha: 0.14)
                : context.bgElevated,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? AppColors.primary : context.borderColor,
              width: selected ? 2 : 1,
            ),
          ),
          child: Icon(icon,
              size: 22,
              color: selected ? AppColors.primary : context.txtSecondary),
        ),
      ),
    );
  }
}

class _OptionRow<T> extends StatelessWidget {
  final String label;
  final T value;
  final Map<T, String> options;
  final ValueChanged<T> onChanged;
  const _OptionRow(
      {required this.label,
      required this.value,
      required this.options,
      required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      SizedBox(
        width: 56,
        child: Text(label,
            style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: context.txtMuted)),
      ),
      Expanded(
        child: Container(
          height: 38,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: context.bgElevated,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(children: [
            for (final e in options.entries)
              Expanded(
                child: GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onChanged(e.key);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color:
                          e.key == value ? context.bgCard : Colors.transparent,
                      borderRadius: BorderRadius.circular(9),
                      boxShadow: e.key == value
                          ? [
                              BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.08),
                                  blurRadius: 6,
                                  offset: const Offset(0, 2))
                            ]
                          : null,
                    ),
                    child: Text(e.value,
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: e.key == value
                                ? AppColors.primary
                                : context.txtSecondary)),
                  ),
                ),
              ),
          ]),
        ),
      ),
    ]);
  }
}

class _SizeSlider extends StatelessWidget {
  final double value;
  final ValueChanged<double> onChanged;
  const _SizeSlider({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final pct = ((value - QrLogo.minFraction) /
            (QrLogo.maxFraction - QrLogo.minFraction) *
            100)
        .round();
    return Row(children: [
      SizedBox(
        width: 56,
        child: Text('Size',
            style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: context.txtMuted)),
      ),
      Expanded(
        child: SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 6,
            activeTrackColor: AppColors.primary,
            inactiveTrackColor: context.bgElevated,
            overlayColor: AppColors.primary.withValues(alpha: 0.12),
            thumbShape: const _RingThumb(),
          ),
          child: Slider(
            value: value,
            min: QrLogo.minFraction,
            max: QrLogo.maxFraction,
            onChanged: onChanged,
            onChangeEnd: (_) => HapticFeedback.selectionClick(),
          ),
        ),
      ),
      SizedBox(
        width: 40,
        child: Text('$pct%',
            textAlign: TextAlign.right,
            style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppColors.primary)),
      ),
    ]);
  }
}

class _RingThumb extends SliderComponentShape {
  const _RingThumb();
  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) => const Size(22, 22);

  @override
  void paint(PaintingContext context, Offset center,
      {required Animation<double> activationAnimation,
      required Animation<double> enableAnimation,
      required bool isDiscrete,
      required TextPainter labelPainter,
      required RenderBox parentBox,
      required SliderThemeData sliderTheme,
      required TextDirection textDirection,
      required double value,
      required double textScaleFactor,
      required Size sizeWithOverflow}) {
    final c = context.canvas;
    c.drawCircle(center + const Offset(0, 1), 11,
        Paint()..color = Colors.black.withValues(alpha: 0.15));
    c.drawCircle(center, 11, Paint()..color = Colors.white);
    c.drawCircle(
        center,
        8.5,
        Paint()
          ..color = AppColors.primary
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3);
  }
}
