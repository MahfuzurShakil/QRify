import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/tip_service.dart';
import '../theme/app_theme.dart';

// ─── Palette: soft "latte" accent + muted brand tones (চোখে আরাম) ────────────
class _C {
  static const latte = Color(0xFFE2B07A);
  static const latteDeep = Color(0xFFC98E55);
  static const lavender = Color(0xFFA894FF);
  static const rose = Color(0xFFE88FAE);
  static const mint = Color(0xFF7FD6B8);
}

class SupportScreen extends StatefulWidget {
  const SupportScreen({super.key});

  @override
  State<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends State<SupportScreen> {
  final _tips = TipService.instance;
  StreamSubscription<void>? _thanksSub;
  String? _selectedId;
  int _supportCount = 0;

  static const _meta = {
    'coffee_small': _TipMeta(Icons.coffee_rounded, 'A Coffee',
        'A little boost for one coding session', _C.latte),
    'coffee_big': _TipMeta(Icons.bakery_dining_rounded, 'Coffee & Croissant',
        'Fuels a whole new feature', _C.lavender,
        popular: true),
    'coffee_cake': _TipMeta(Icons.cake_rounded, 'Coffee & Cake',
        'Made my week. You\'re a hero!', _C.rose),
  };

  @override
  void initState() {
    super.initState();
    _tips.addListener(_refresh);
    _thanksSub = _tips.onThanks.listen((_) => _onThanks());
    _tips.init();
    _loadCount();
  }

  @override
  void dispose() {
    _tips.removeListener(_refresh);
    _thanksSub?.cancel();
    super.dispose();
  }

  void _refresh() {
    if (!mounted) return;
    setState(() {
      if (_selectedId == null && _tips.products.isNotEmpty) {
        _selectedId = _tips.products
            .firstWhere((p) => p.id == 'coffee_big',
                orElse: () => _tips.products.first)
            .id;
      }
    });
  }

  Future<void> _loadCount() async {
    final p = await SharedPreferences.getInstance();
    if (mounted) setState(() => _supportCount = p.getInt('tip_count') ?? 0);
  }

  Future<void> _onThanks() async {
    final p = await SharedPreferences.getInstance();
    _supportCount = (p.getInt('tip_count') ?? 0) + 1;
    await p.setInt('tip_count', _supportCount);
    if (!mounted) return;
    setState(() {});
    HapticFeedback.heavyImpact();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _ThanksSheet(count: _supportCount),
    );
  }

  ProductDetails? get _selected {
    for (final p in _tips.products) {
      if (p.id == _selectedId) return p;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final sel = _selected;
    final selMeta = sel == null ? null : _meta[sel.id];
    return Scaffold(
      backgroundColor: context.bgDeep,
      body: Stack(
        children: [
          // Soft ambient glow (no harsh full gradient)
          Positioned(
            top: -140,
            left: -60,
            right: -60,
            child: Container(
              height: 420,
              decoration: BoxDecoration(
                gradient: RadialGradient(colors: [
                  _C.latte.withValues(alpha: context.isDark ? 0.16 : 0.22),
                  Colors.transparent,
                ]),
              ),
            ),
          ),
          SafeArea(
            child: CustomScrollView(
              slivers: [
                SliverToBoxAdapter(child: _topBar(context)),
                SliverToBoxAdapter(child: _hero(context)),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 130),
                  sliver: SliverList.list(children: [
                    _label(context, 'CHOOSE YOUR TREAT'),
                    const SizedBox(height: 12),
                    ..._options(),
                    const SizedBox(height: 20),
                    _trustRow(context),
                  ]),
                ),
              ],
            ),
          ),
          // ── Sticky CTA ──
          if (sel != null)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      context.bgDeep.withValues(alpha: 0),
                      context.bgDeep
                    ],
                    stops: const [0, 0.35],
                  ),
                ),
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: _CtaButton(
                      icon: selMeta?.icon ?? Icons.favorite_rounded,
                      label: _tips.purchasing
                          ? 'Opening Google Play…'
                          : 'Support with ${sel.price}',
                      busy: _tips.purchasing,
                      onTap: () {
                        HapticFeedback.mediumImpact();
                        _tips.buy(sel);
                      },
                    ),
                  ),
                ),
              ).animate().slideY(
                  begin: 1, duration: 450.ms, curve: Curves.easeOutCubic),
            ),
        ],
      ),
    );
  }

  Widget _topBar(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.pop(context),
            style: IconButton.styleFrom(
              backgroundColor: context.bgCard,
              side: BorderSide(color: context.borderColor),
              fixedSize: const Size(44, 44),
            ),
            icon: Icon(Icons.arrow_back_rounded, color: context.txtPrimary),
          ),
          const Spacer(),
          if (_supportCount > 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: _C.latte.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: _C.latte.withValues(alpha: 0.35)),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.workspace_premium_rounded,
                    size: 16, color: _C.latte),
                const SizedBox(width: 6),
                Text('Supporter · $_supportCount',
                    style: const TextStyle(
                        color: _C.latte,
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5)),
              ]),
            ).animate().fadeIn().shimmer(
                delay: 400.ms, duration: 1600.ms, color: Colors.white24),
        ],
      ),
    );
  }

  Widget _hero(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
      child: Column(
        children: [
          // Cup with soft ring + rising steam
          SizedBox(
            width: 132,
            height: 132,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  width: 132,
                  height: 132,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                        color: _C.latte.withValues(alpha: 0.18), width: 1),
                  ),
                ).animate(onPlay: (c) => c.repeat(reverse: true)).scale(
                    begin: const Offset(0.94, 0.94),
                    end: const Offset(1.04, 1.04),
                    duration: 2200.ms,
                    curve: Curves.easeInOut),
                Container(
                  width: 100,
                  height: 100,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        _C.latte.withValues(alpha: 0.28),
                        _C.latteDeep.withValues(alpha: 0.10),
                      ],
                    ),
                    border: Border.all(
                        color: _C.latte.withValues(alpha: 0.4), width: 1),
                    boxShadow: [
                      BoxShadow(
                          color: _C.latte.withValues(alpha: 0.25),
                          blurRadius: 40,
                          spreadRadius: 2),
                    ],
                  ),
                ),
                for (var i = 0; i < 3; i++)
                  Positioned(
                    top: 22,
                    left: 54.0 + i * 9,
                    child: Container(
                      width: 3,
                      height: 14,
                      decoration: BoxDecoration(
                        color: _C.latte.withValues(alpha: 0.7),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    )
                        .animate(onPlay: (c) => c.repeat(), delay: (i * 350).ms)
                        .fadeIn(duration: 500.ms)
                        .moveY(begin: 6, end: -10, duration: 1400.ms)
                        .fadeOut(delay: 700.ms, duration: 700.ms),
                  ),
                const Padding(
                  padding: EdgeInsets.only(top: 10),
                  child: Icon(Icons.coffee_rounded, size: 46, color: _C.latte),
                ),
              ],
            ),
          ).animate().scale(
              begin: const Offset(0.7, 0.7),
              duration: 600.ms,
              curve: Curves.easeOutBack),
          const SizedBox(height: 18),
          Text(
            'Buy me a coffee',
            style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.6,
                color: context.txtPrimary),
          ).animate().fadeIn(delay: 120.ms).slideY(begin: 0.25),
          const SizedBox(height: 10),
          Text(
            'QRify is free and ad-free. If it saves you time, a small tip '
            'helps me keep it fast, clean and growing.',
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: 15, height: 1.5, color: context.txtSecondary),
          ).animate().fadeIn(delay: 220.ms),
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _perk(context, Icons.block_rounded, 'No ads', _C.mint, 0),
              _dot(context),
              _perk(context, Icons.auto_awesome_rounded, 'New features',
                  _C.lavender, 1),
              _dot(context),
              _perk(context, Icons.favorite_rounded, 'Indie made', _C.rose, 2),
            ],
          ),
        ],
      ),
    );
  }

  Widget _perk(
      BuildContext context, IconData icon, String text, Color c, int i) {
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 15, color: c),
      const SizedBox(width: 5),
      Text(text,
          style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: context.txtSecondary)),
    ]).animate().fadeIn(delay: (320 + i * 90).ms);
  }

  Widget _dot(BuildContext context) => Container(
        width: 3,
        height: 3,
        margin: const EdgeInsets.symmetric(horizontal: 10),
        decoration:
            BoxDecoration(color: context.txtMuted, shape: BoxShape.circle),
      );

  Widget _label(BuildContext context, String t) => Text(t,
      style: TextStyle(
          fontSize: 12,
          letterSpacing: 1.4,
          fontWeight: FontWeight.w700,
          color: context.txtMuted));

  Widget _trustRow(BuildContext context) => Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.verified_user_rounded, size: 15, color: context.txtMuted),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              'Secure payment by Google Play · One-time · Optional',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: context.txtMuted),
            ),
          ),
        ],
      );

  List<Widget> _options() {
    if (_tips.loading) {
      return List.generate(
        3,
        (i) => Container(
          height: 84,
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            color: context.bgCard,
            borderRadius: BorderRadius.circular(20),
          ),
        ).animate(onPlay: (c) => c.repeat()).shimmer(duration: 1200.ms),
      );
    }
    if (_tips.products.isEmpty) {
      return [
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: context.bgCard,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: context.borderColor),
          ),
          child: Column(children: [
            Icon(Icons.cloud_off_rounded, size: 40, color: context.txtMuted),
            const SizedBox(height: 10),
            Text(_tips.error ?? 'Tips are not available right now.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 15, color: context.txtSecondary)),
            if (_tips.details != null) ...[
              const SizedBox(height: 8),
              // Play এর আসল response — কেন দাম আসছে না সেটা এখান থেকে বোঝা যায়
              SelectableText(_tips.details!,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11.5, color: context.txtMuted)),
            ],
            const SizedBox(height: 10),
            FilledButton.tonal(
                onPressed: _tips.init, child: const Text('Try again')),
          ]),
        ),
      ];
    }
    return [
      for (var i = 0; i < _tips.products.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: _TipCard(
            product: _tips.products[i],
            meta: _meta[_tips.products[i].id] ??
                _TipMeta(Icons.favorite_rounded, _tips.products[i].title, '',
                    _C.lavender),
            selected: _tips.products[i].id == _selectedId,
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() => _selectedId = _tips.products[i].id);
            },
          )
              .animate(delay: (120 * i).ms)
              .fadeIn()
              .slideY(begin: 0.15, curve: Curves.easeOutCubic),
        ),
    ];
  }
}

// ─── Models & widgets ─────────────────────────────────────────────────────────
class _TipMeta {
  final IconData icon;
  final String title, subtitle;
  final Color color;
  final bool popular;
  const _TipMeta(this.icon, this.title, this.subtitle, this.color,
      {this.popular = false});
}

class _TipCard extends StatelessWidget {
  final ProductDetails product;
  final _TipMeta meta;
  final bool selected;
  final VoidCallback onTap;

  const _TipCard(
      {required this.product,
      required this.meta,
      required this.selected,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = meta.color;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: AnimatedContainer(
          duration: 280.ms,
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.fromLTRB(14, 14, 16, 14),
          decoration: BoxDecoration(
            color: selected
                ? Color.alphaBlend(c.withValues(alpha: 0.08), context.bgCard)
                : context.bgCard,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected ? c.withValues(alpha: 0.7) : context.borderColor,
              width: selected ? 1.5 : 1,
            ),
            boxShadow: selected
                ? [
                    BoxShadow(
                        color: c.withValues(alpha: 0.18),
                        blurRadius: 24,
                        offset: const Offset(0, 8))
                  ]
                : null,
          ),
          child: Row(
            children: [
              AnimatedContainer(
                duration: 280.ms,
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  color: c.withValues(alpha: selected ? 0.22 : 0.12),
                ),
                child: Icon(meta.icon, color: c, size: 26),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        Text(meta.title,
                            style: TextStyle(
                                fontSize: 16.5,
                                fontWeight: FontWeight.w700,
                                color: context.txtPrimary)),
                        if (meta.popular)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: c.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text('POPULAR',
                                style: TextStyle(
                                    color: c,
                                    fontSize: 9.5,
                                    letterSpacing: 0.8,
                                    fontWeight: FontWeight.w800)),
                          ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(meta.subtitle,
                        style: TextStyle(
                            fontSize: 13.5, color: context.txtSecondary)),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(product.price,
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: context.txtPrimary)),
                  const SizedBox(height: 8),
                  AnimatedContainer(
                    duration: 250.ms,
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: selected ? c : Colors.transparent,
                      border: selected
                          ? null
                          : Border.all(color: context.txtMuted, width: 1.5),
                    ),
                    child: selected
                        ? const Icon(Icons.check_rounded,
                            size: 15, color: Color(0xFF14121C))
                        : null,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CtaButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool busy;
  final VoidCallback onTap;
  const _CtaButton(
      {required this.icon,
      required this.label,
      required this.busy,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    const fg = Color(0xFF241608);
    return GestureDetector(
      onTap: busy ? null : onTap,
      child: Container(
        height: 58,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          gradient:
              const LinearGradient(colors: [Color(0xFFEDC08F), _C.latteDeep]),
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            BoxShadow(
                color: _C.latte.withValues(alpha: 0.30),
                blurRadius: 22,
                offset: const Offset(0, 10)),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: fg))
                : Icon(icon, color: fg, size: 22),
            const SizedBox(width: 10),
            Text(label,
                style: const TextStyle(
                    color: fg, fontSize: 17, fontWeight: FontWeight.w800)),
          ],
        ),
      )
          .animate(onPlay: (c) => c.repeat())
          .shimmer(delay: 3000.ms, duration: 1400.ms, color: Colors.white38),
    );
  }
}

// ─── Thank-you sheet with confetti ────────────────────────────────────────────
class _ThanksSheet extends StatelessWidget {
  final int count;
  const _ThanksSheet({required this.count});

  @override
  Widget build(BuildContext context) {
    final rnd = Random();
    const colors = [_C.latte, _C.lavender, _C.rose, _C.mint];
    final w = MediaQuery.of(context).size.width;
    return Container(
      margin: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: context.bgCard,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: context.borderColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          for (var i = 0; i < 30; i++)
            Positioned(
              left: rnd.nextDouble() * (w - 40),
              top: -12,
              child: Container(
                width: 7,
                height: i.isEven ? 7 : 12,
                decoration: BoxDecoration(
                  color: colors[i % colors.length],
                  borderRadius: BorderRadius.circular(i.isEven ? 4 : 2),
                ),
              )
                  .animate(delay: rnd.nextInt(600).ms)
                  .moveY(
                      end: 360,
                      duration: (1500 + rnd.nextInt(900)).ms,
                      curve: Curves.easeIn)
                  .rotate(end: rnd.nextDouble() * 3)
                  .fadeOut(delay: 1300.ms, duration: 800.ms),
            ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 32, 24, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 84,
                    height: 84,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _C.rose.withValues(alpha: 0.15),
                      border: Border.all(color: _C.rose.withValues(alpha: 0.4)),
                    ),
                    child: const Icon(Icons.favorite_rounded,
                        color: _C.rose, size: 42),
                  )
                      .animate()
                      .scale(duration: 700.ms, curve: Curves.elasticOut)
                      .then()
                      .shake(hz: 2, duration: 500.ms),
                  const SizedBox(height: 16),
                  Text('Thank you so much!',
                      style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          color: context.txtPrimary)),
                  const SizedBox(height: 8),
                  Text(
                    count > 1
                        ? 'That\'s coffee #$count from you. You\'re officially a QRify legend.'
                        : 'You just made my day. Your support keeps QRify free and growing.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: 15, height: 1.5, color: context.txtSecondary),
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: _C.latte,
                        foregroundColor: const Color(0xFF241608),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16)),
                      ),
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Back to QRify',
                          style: TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w700)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    )
        .animate()
        .slideY(begin: 0.3, duration: 420.ms, curve: Curves.easeOutCubic);
  }
}
