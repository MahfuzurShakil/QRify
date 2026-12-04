import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/export_service.dart';
import '../theme/app_theme.dart';
import 'common_widgets.dart';

/// Save / Share buttons under a generated code, plus one-tap WhatsApp and
/// Messenger, and the "Made with QRify" label switch.
class ExportActions extends StatefulWidget {
  final Future<void> Function(ExportTarget target) onExport;
  final bool busy;
  final Color? color;

  const ExportActions({
    super.key,
    required this.onExport,
    required this.busy,
    this.color,
  });

  @override
  State<ExportActions> createState() => _ExportActionsState();
}

class _ExportActionsState extends State<ExportActions> {
  Set<String> _apps = {};
  bool _label = true;

  @override
  void initState() {
    super.initState();
    ExportService.installedApps().then((a) {
      if (mounted) setState(() => _apps = a);
    });
    ExportService.labelOn().then((v) {
      if (mounted) setState(() => _label = v);
    });
  }

  bool get _hasWhatsApp =>
      _apps.contains(ShareApp.whatsapp) ||
      _apps.contains(ShareApp.whatsappBusiness);
  bool get _hasMessenger => _apps.contains(ShareApp.messenger);

  Future<void> _openSaveSheet() async {
    HapticFeedback.selectionClick();
    final target = await showModalBottomSheet<ExportTarget>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => const _SaveSheet(),
    );
    if (target != null) await widget.onExport(target);
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Row(children: [
        Expanded(
          child: ActionButton(
            label: 'Save',
            icon: Icons.download_rounded,
            onTap: _openSaveSheet,
            isLoading: widget.busy,
            color: widget.color,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: ActionButton(
            label: 'Share',
            icon: Icons.share_rounded,
            onTap: () => widget.onExport(ExportTarget.share),
            outlined: true,
          ),
        ),
      ]),
      if (_hasWhatsApp || _hasMessenger) ...[
        const SizedBox(height: 10),
        Row(children: [
          if (_hasWhatsApp)
            Expanded(
              child: _AppChip(
                label: 'WhatsApp',
                icon: Icons.chat_rounded,
                color: const Color(0xFF25D366),
                onTap: () => widget.onExport(ExportTarget.whatsapp),
              ),
            ),
          if (_hasWhatsApp && _hasMessenger) const SizedBox(width: 10),
          if (_hasMessenger)
            Expanded(
              child: _AppChip(
                label: 'Messenger',
                icon: Icons.forum_rounded,
                color: const Color(0xFF0A7CFF),
                onTap: () => widget.onExport(ExportTarget.messenger),
              ),
            ),
        ]),
      ],
      const SizedBox(height: 6),
      InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => _setLabel(!_label),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          child: Row(children: [
            Icon(Icons.sell_outlined, size: 16, color: context.txtMuted),
            const SizedBox(width: 8),
            Expanded(
              child: Text('"Made with QRify" under the code',
                  style: TextStyle(fontSize: 13, color: context.txtSecondary)),
            ),
            Transform.scale(
              scale: 0.8,
              child: Switch.adaptive(
                value: _label,
                onChanged: _setLabel,
                activeColor: widget.color ?? AppColors.primary,
              ),
            ),
          ]),
        ),
      ),
    ]);
  }

  void _setLabel(bool v) {
    HapticFeedback.selectionClick();
    setState(() => _label = v);
    ExportService.setLabel(v);
  }
}

class _AppChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _AppChip({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(12);
    return Material(
      color: color.withOpacity(context.isDark ? 0.16 : 0.10),
      borderRadius: radius,
      child: InkWell(
        borderRadius: radius,
        onTap: () {
          HapticFeedback.lightImpact();
          onTap();
        },
        child: SizedBox(
          height: 42,
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(width: 8),
            Text(label,
                style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: context.txtPrimary)),
          ]),
        ),
      ),
    );
  }
}

class _SaveSheet extends StatelessWidget {
  const _SaveSheet();

  @override
  Widget build(BuildContext context) {
    Widget tile(ExportTarget t, IconData icon, String title, String sub) =>
        ListTile(
          leading: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: AppColors.primary.withOpacity(0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: context.accent),
          ),
          title: Text(title,
              style: TextStyle(
                  fontWeight: FontWeight.w700, color: context.txtPrimary)),
          subtitle: Text(sub,
              style: TextStyle(fontSize: 12.5, color: context.txtMuted)),
          onTap: () => Navigator.pop(context, t),
        );

    return SafeArea(
      child: Container(
        margin: const EdgeInsets.all(12),
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: context.bgCard,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: context.borderColor),
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 36,
            height: 4,
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
                color: context.borderColor,
                borderRadius: BorderRadius.circular(2)),
          ),
          tile(ExportTarget.gallery, Icons.image_rounded, 'Image (HD PNG)',
              'Saved to your gallery, sharp enough to print'),
          tile(ExportTarget.pdf, Icons.picture_as_pdf_rounded,
              'PDF for printing', 'A4 page, saved to Downloads'),
        ]),
      ),
    );
  }
}
