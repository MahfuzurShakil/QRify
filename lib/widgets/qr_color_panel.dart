import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';
import '../theme/app_theme.dart';

// ─── QR color customization: curated swatches + custom picker ────────────────
class QRColorPanel extends StatelessWidget {
  final Color fg;
  final Color bg;
  final void Function(Color fg, Color bg) onChange;

  /// "QR" বা "Barcode" — label আর picker title এ দেখায়
  final String kind;

  const QRColorPanel(
      {super.key,
      required this.fg,
      required this.bg,
      required this.onChange,
      this.kind = 'QR'});

  // Dark, high-contrast tones — সব scanner এ ঠিকমতো পড়া যায়
  static const codeColors = <(String, Color)>[
    ('Classic', Color(0xFF111111)),
    ('Royal', Color(0xFF4527C9)),
    ('Ocean', Color(0xFF0B5CAD)),
    ('Teal', Color(0xFF00695C)),
    ('Forest', Color(0xFF1B5E20)),
    ('Crimson', Color(0xFFB0123F)),
    ('Sunset', Color(0xFFC2410C)),
    ('Cocoa', Color(0xFF5D3A1A)),
    ('Berry', Color(0xFF8E1F6F)),
    ('Slate', Color(0xFF334155)),
  ];

  static const bgColors = <(String, Color)>[
    ('White', Color(0xFFFFFFFF)),
    ('Cream', Color(0xFFFFF8E7)),
    ('Lavender', Color(0xFFF1ECFF)),
    ('Mint', Color(0xFFE8F8F1)),
    ('Sky', Color(0xFFE8F3FF)),
    ('Blush', Color(0xFFFFEEF2)),
  ];

  static double _contrast(Color a, Color b) {
    final la = a.computeLuminance(), lb = b.computeLuminance();
    return (max(la, lb) + 0.05) / (min(la, lb) + 0.05);
  }

  bool _isCustom(Color c, List<(String, Color)> list) =>
      !list.any((e) => e.$2.toARGB32() == c.toARGB32());

  Future<void> _pick(BuildContext context, {required bool forCode}) async {
    HapticFeedback.selectionClick();
    final picked = await showModalBottomSheet<Color>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _PickerSheet(
        initial: forCode ? fg : bg,
        other: forCode ? bg : fg,
        forCode: forCode,
        kind: kind,
      ),
    );
    if (picked == null) return;
    forCode ? onChange(picked, bg) : onChange(fg, picked);
  }

  @override
  Widget build(BuildContext context) {
    final contrast = _contrast(fg, bg);
    final inverted = fg.computeLuminance() > bg.computeLuminance();
    final warn = contrast < 4 || inverted;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Expanded(
              child: _header(
                  context,
                  kind == 'QR'
                      ? Icons.qr_code_2_rounded
                      : Icons.view_week_rounded,
                  '$kind color',
                  _nameOf(fg, codeColors))),
          if (fg.toARGB32() != 0xFF111111 || bg.toARGB32() != 0xFFFFFFFF)
            GestureDetector(
              onTap: () {
                HapticFeedback.lightImpact();
                onChange(const Color(0xFF111111), Colors.white);
              },
              child: const Padding(
                padding: EdgeInsets.only(left: 12),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.restart_alt_rounded,
                      size: 16, color: AppColors.primary),
                  SizedBox(width: 3),
                  Text('Reset',
                      style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary)),
                ]),
              ),
            ),
        ]),
        const SizedBox(height: 10),
        _Fade(
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              _CustomSwatch(
                selected: _isCustom(fg, codeColors),
                current: _isCustom(fg, codeColors) ? fg : null,
                onTap: () => _pick(context, forCode: true),
              ),
              const _Divider(),
              for (final c in codeColors)
                _Swatch(
                  color: c.$2,
                  selected: c.$2.toARGB32() == fg.toARGB32(),
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onChange(c.$2, bg);
                  },
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _header(context, Icons.format_color_fill_rounded, 'Background',
            _nameOf(bg, bgColors)),
        const SizedBox(height: 10),
        _Fade(
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              _CustomSwatch(
                selected: _isCustom(bg, bgColors),
                current: _isCustom(bg, bgColors) ? bg : null,
                onTap: () => _pick(context, forCode: false),
              ),
              const _Divider(),
              for (final c in bgColors)
                _Swatch(
                  color: c.$2,
                  selected: c.$2.toARGB32() == bg.toARGB32(),
                  light: true,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onChange(fg, c.$2);
                  },
                ),
            ],
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 250),
          child: warn
              ? Container(
                  margin: const EdgeInsets.only(top: 12),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: AppColors.warning.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                        color: AppColors.warning.withValues(alpha: 0.35)),
                  ),
                  child: Row(children: [
                    const Icon(Icons.warning_amber_rounded,
                        size: 18, color: AppColors.warning),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        inverted
                            ? 'Code is lighter than the background. Many scanners can\'t read this.'
                            : 'Low contrast. Pick a darker code or lighter background so it scans reliably.',
                        style: const TextStyle(
                            fontSize: 12.5,
                            height: 1.35,
                            color: AppColors.warning),
                      ),
                    ),
                  ]),
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }

  String _nameOf(Color c, List<(String, Color)> list) {
    for (final e in list) {
      if (e.$2.toARGB32() == c.toARGB32()) return e.$1;
    }
    return '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }

  Widget _header(
          BuildContext context, IconData icon, String title, String value) =>
      Row(children: [
        Icon(icon, size: 16, color: context.txtMuted),
        const SizedBox(width: 6),
        Text(title,
            style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: context.txtSecondary)),
        const Spacer(),
        Text(value,
            style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: context.txtMuted)),
      ]);
}

class _Swatch extends StatelessWidget {
  final Color color;
  final bool selected;
  final bool light;
  final VoidCallback onTap;
  const _Swatch(
      {required this.color,
      required this.selected,
      required this.onTap,
      this.light = false});

  @override
  Widget build(BuildContext context) {
    final check = light ? const Color(0xFF111111) : Colors.white;
    return Padding(
      padding: const EdgeInsets.only(right: 10),
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 46,
          height: 46,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: selected ? AppColors.primary : Colors.transparent,
              width: 2,
            ),
          ),
          child: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color,
              border: Border.all(color: context.borderColor, width: 1),
            ),
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 200),
              opacity: selected ? 1 : 0,
              child: Icon(Icons.check_rounded, size: 18, color: check),
            ),
          ),
        ),
      ),
    );
  }
}

class _CustomSwatch extends StatelessWidget {
  final bool selected;
  final Color? current;
  final VoidCallback onTap;
  const _CustomSwatch(
      {required this.selected, required this.current, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 46,
        height: 46,
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: selected ? AppColors.primary : Colors.transparent,
            width: 2,
          ),
        ),
        child: Container(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: current == null
                ? const SweepGradient(colors: [
                    Color(0xFFFF5C6C),
                    Color(0xFFFFB547),
                    Color(0xFF2EE6A8),
                    Color(0xFF3FA9F5),
                    Color(0xFF7C5CFF),
                    Color(0xFFFF5C6C),
                  ])
                : null,
            color: current,
          ),
          child: Icon(
            current == null ? Icons.add_rounded : Icons.edit_rounded,
            size: 18,
            color: current == null || current!.computeLuminance() < 0.5
                ? Colors.white
                : const Color(0xFF111111),
          ),
        ),
      ),
    );
  }
}

class _PickerSheet extends StatefulWidget {
  final Color initial;
  final Color other;
  final bool forCode;
  final String kind;
  const _PickerSheet(
      {required this.initial,
      required this.other,
      required this.forCode,
      required this.kind});

  @override
  State<_PickerSheet> createState() => _PickerSheetState();
}

class _PickerSheetState extends State<_PickerSheet> {
  late Color _c = widget.initial;

  @override
  Widget build(BuildContext context) {
    final fg = widget.forCode ? _c : widget.other;
    final bg = widget.forCode ? widget.other : _c;
    final ok = QRColorPanel._contrast(fg, bg) >= 4 &&
        fg.computeLuminance() <= bg.computeLuminance();

    final okColor =
        context.isDark ? AppColors.success : const Color(0xFF0E8A5F);
    return Container(
      margin: const EdgeInsets.all(12),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
      decoration: BoxDecoration(
        color: context.bgCard,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: context.borderColor),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                  color: context.borderColor,
                  borderRadius: BorderRadius.circular(2)),
            ),
            const SizedBox(height: 16),
            Row(children: [
              Text(
                  widget.forCode
                      ? 'Custom ${widget.kind} color'
                      : 'Custom background',
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: context.txtPrimary)),
              const Spacer(),
              // Live mini preview
              Container(
                width: 44,
                height: 44,
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: context.borderColor),
                ),
                child: Icon(
                    widget.kind == 'QR'
                        ? Icons.qr_code_2_rounded
                        : Icons.view_week_rounded,
                    color: fg,
                    size: 30),
              ),
            ]),
            const SizedBox(height: 12),
            ColorPicker(
              pickerColor: _c,
              onColorChanged: (c) => setState(() => _c = c),
              enableAlpha: false,
              displayThumbColor: true,
              portraitOnly: true,
              colorPickerWidth: MediaQuery.of(context).size.width - 64,
              pickerAreaHeightPercent: 0.6,
              pickerAreaBorderRadius: BorderRadius.circular(16),
              labelTypes: const [],
              hexInputBar: true,
            ),
            const SizedBox(height: 4),
            Row(children: [
              Icon(
                  ok ? Icons.check_circle_rounded : Icons.warning_amber_rounded,
                  size: 16,
                  color: ok ? okColor : AppColors.warning),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                    ok
                        ? 'Great contrast. This will scan easily.'
                        : 'Low contrast. It may not scan on some phones.',
                    style: TextStyle(
                        fontSize: 12.5,
                        color: ok ? okColor : AppColors.warning)),
              ),
            ]),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: context.borderColor),
                    foregroundColor: context.txtSecondary,
                    minimumSize: const Size.fromHeight(50),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    minimumSize: const Size.fromHeight(50),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: () => Navigator.pop(context, _c),
                  child: const Text('Apply',
                      style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
            ]),
          ],
        ),
      ),
    );
  }
}

class _Divider extends StatelessWidget {
  const _Divider();
  @override
  Widget build(BuildContext context) => Container(
        width: 1,
        margin: const EdgeInsets.fromLTRB(2, 10, 12, 10),
        color: context.borderColor,
      );
}

// Right edge fade — বোঝায় যে আরও color আছে, scroll করা যায়
class _Fade extends StatelessWidget {
  final Widget child;
  const _Fade({required this.child});
  @override
  Widget build(BuildContext context) => SizedBox(
        height: 46,
        child: ShaderMask(
          shaderCallback: (r) => const LinearGradient(
            colors: [Colors.white, Colors.white, Colors.transparent],
            stops: [0, 0.88, 1],
          ).createShader(r),
          blendMode: BlendMode.dstIn,
          child: child,
        ),
      );
}
