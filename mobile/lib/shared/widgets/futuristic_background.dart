import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';

class FuturisticBackground extends StatelessWidget {
  final Widget child;
  final bool showGrid;

  const FuturisticBackground({
    super.key,
    required this.child,
    this.showGrid = true,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        // Deep Obsidian base
        Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFF06070B),
                AppColors.voidBlack,
                Color(0xFF0A080C),
              ],
            ),
          ),
        ),
        // Ambient Crimson Glow Orb top-right
        Positioned(
          top: -120,
          right: -90,
          child: IgnorePointer(
            child: Container(
              width: 300,
              height: 300,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    AppColors.crimson.withValues(alpha: 0.22),
                    AppColors.crimson.withValues(alpha: 0.04),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
        ),
        // Subtle Kinetic Cyan accent orb bottom-left
        Positioned(
          bottom: -140,
          left: -100,
          child: IgnorePointer(
            child: Container(
              width: 280,
              height: 280,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    AppColors.cyan.withValues(alpha: 0.08),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
        ),
        if (showGrid)
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(painter: _CyberGridPainter()),
            ),
          ),
        child,
      ],
    );
  }
}

class _CyberGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.white.withValues(alpha: 0.025)
      ..strokeWidth = 0.7;

    const step = 44.0;
    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
