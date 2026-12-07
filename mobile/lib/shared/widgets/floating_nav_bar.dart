import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import 'app_motion.dart';

/// Item individual exibido na [FloatingCurvedNavBar].
class FloatingNavItem {
  const FloatingNavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.badge = 0,
    this.key,
  });

  final Key? key;
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int badge;
}

/// Ação circular central elevada (encaixada no recorte côncavo da barra).
class FloatingNavCenterAction {
  const FloatingNavCenterAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.selected = false,
    this.key,
  });

  final Key? key;
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool selected;
}

/// Barra de navegação flutuante em formato pílula com sombra macia,
/// recorte côncavo central orgânico (quando há [centerAction]) e
/// indicador minimalista de ponto verde sob o item ativo.
class FloatingCurvedNavBar extends StatelessWidget {
  const FloatingCurvedNavBar({
    required this.items,
    this.centerAction,
    super.key,
  });

  final List<FloatingNavItem> items;
  final FloatingNavCenterAction? centerAction;

  static const double _barHeight = 64;
  static const double _barRadius = 28;
  static const double _fabSize = 56;
  static const double _topOverflow = 24;
  static const Color _inactiveIcon = Color(0xFFB0B8B3);

  @override
  Widget build(BuildContext context) {
    final hasCenter = centerAction != null;
    final bottomPadding = math.max(MediaQuery.paddingOf(context).bottom, 14.0);
    final leftCount = hasCenter ? (items.length / 2).floor() : items.length;
    final leftItems = items.take(leftCount).toList();
    final rightItems = hasCenter ? items.skip(leftCount).toList() : const <FloatingNavItem>[];
    final totalHeight = _barHeight + (hasCenter ? _topOverflow : 0);

    return SafeArea(
      top: false,
      bottom: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, bottomPadding),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: SizedBox(
              height: totalHeight,
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.bottomCenter,
                children: [
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: _barHeight,
                    child: CustomPaint(
                      painter: _FloatingBarPainter(
                        hasNotch: hasCenter,
                        radius: _barRadius,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Row(
                          children: [
                            for (final item in leftItems) _NavIconTile(item: item),
                            if (hasCenter)
                              Expanded(
                                flex: 2,
                                child: Align(
                                  alignment: Alignment.bottomCenter,
                                  child: Padding(
                                    padding: const EdgeInsets.only(bottom: 10),
                                    child: _ActiveDot(
                                      visible: centerAction!.selected,
                                    ),
                                  ),
                                ),
                              ),
                            for (final item in rightItems) _NavIconTile(item: item),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (hasCenter)
                    Positioned(
                      top: 0,
                      child: Tooltip(
                        message: centerAction!.label,
                        child: AppTapScale(
                          key: centerAction!.key,
                          semanticLabel: centerAction!.label,
                          scale: 0.92,
                          onTap: centerAction!.onTap,
                          child: Container(
                            width: _fabSize,
                            height: _fabSize,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  AppColors.gradientStart,
                                  AppColors.primary,
                                ],
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Color(0x361E6A43),
                                  blurRadius: 16,
                                  offset: Offset(0, 6),
                                ),
                              ],
                            ),
                            child: Icon(
                              centerAction!.icon,
                              size: 26,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavIconTile extends StatelessWidget {
  const _NavIconTile({required this.item});

  final FloatingNavItem item;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Tooltip(
      message: item.label,
      child: Semantics(
        button: true,
        selected: item.selected,
        label: item.label,
        child: AppTapScale(
          key: item.key,
          onTap: item.onTap,
          scale: 0.90,
          child: SizedBox(
            height: FloatingCurvedNavBar._barHeight,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Badge.count(
                  count: item.badge,
                  isLabelVisible: item.badge > 0,
                  backgroundColor: AppColors.primary,
                  textStyle: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    child: Icon(
                      item.icon,
                      key: ValueKey('${item.label}_${item.selected}'),
                      size: 22.5,
                      color: item.selected
                          ? AppColors.primary
                          : FloatingCurvedNavBar._inactiveIcon,
                    ),
                  ),
                ),
                const SizedBox(height: 5),
                _ActiveDot(visible: item.selected),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _ActiveDot extends StatelessWidget {
  const _ActiveDot({required this.visible});

  final bool visible;

  @override
  Widget build(BuildContext context) => AnimatedOpacity(
    duration: const Duration(milliseconds: 200),
    curve: Curves.easeOutCubic,
    opacity: visible ? 1 : 0,
    child: AnimatedScale(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      scale: visible ? 1 : 0.3,
      child: Container(
        width: 5.5,
        height: 5.5,
        decoration: const BoxDecoration(
          color: AppColors.primary,
          shape: BoxShape.circle,
        ),
      ),
    ),
  );
}

class _FloatingBarPainter extends CustomPainter {
  const _FloatingBarPainter({
    required this.hasNotch,
    required this.radius,
  });

  final bool hasNotch;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final path = _buildPath(size);

    // Sombra ampla e macia com leve tint esmeralda (sem bordas duras).
    final outerShadow = Paint()
      ..color = const Color(0x18154B2D)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18);
    canvas.save();
    canvas.translate(0, 8);
    canvas.drawPath(path, outerShadow);
    canvas.restore();

    final contactShadow = Paint()
      ..color = const Color(0x0C154B2D)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
    canvas.save();
    canvas.translate(0, 2);
    canvas.drawPath(path, contactShadow);
    canvas.restore();

    final fill = Paint()
      ..color = AppColors.background
      ..style = PaintingStyle.fill;
    canvas.drawPath(path, fill);
  }

  Path _buildPath(Size size) {
    final w = size.width;
    final h = size.height;
    final r = math.min(radius, h / 2);

    if (!hasNotch) {
      return Path()
        ..addRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(0, 0, w, h),
            Radius.circular(r),
          ),
        );
    }

    final cx = w / 2;
    const halfSpan = 56.0;
    const depth = 38.0;

    return Path()
      ..moveTo(r, 0)
      ..lineTo(cx - halfSpan, 0)
      ..cubicTo(
        cx - 38,
        0,
        cx - 34,
        depth,
        cx,
        depth,
      )
      ..cubicTo(
        cx + 34,
        depth,
        cx + 38,
        0,
        cx + halfSpan,
        0,
      )
      ..lineTo(w - r, 0)
      ..arcToPoint(Offset(w, r), radius: Radius.circular(r))
      ..lineTo(w, h - r)
      ..arcToPoint(Offset(w - r, h), radius: Radius.circular(r))
      ..lineTo(r, h)
      ..arcToPoint(Offset(0, h - r), radius: Radius.circular(r))
      ..lineTo(0, r)
      ..arcToPoint(Offset(r, 0), radius: Radius.circular(r))
      ..close();
  }

  @override
  bool shouldRepaint(covariant _FloatingBarPainter oldDelegate) =>
      oldDelegate.hasNotch != hasNotch || oldDelegate.radius != radius;
}
