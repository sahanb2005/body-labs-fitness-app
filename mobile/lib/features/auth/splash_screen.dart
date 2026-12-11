import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/futuristic_background.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ringController;

  @override
  void initState() {
    super.initState();
    _ringController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat();
  }

  @override
  void dispose() {
    _ringController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: FuturisticBackground(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 196,
                height: 196,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    AnimatedBuilder(
                      animation: _ringController,
                      builder: (_, __) => CustomPaint(
                        size: const Size(196, 196),
                        painter: _EnergyRingPainter(_ringController.value),
                      ),
                    ),
                    Container(
                      width: 158,
                      height: 158,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.crimson.withValues(alpha: 0.35),
                            blurRadius: 34,
                            spreadRadius: 2,
                          ),
                        ],
                      ),
                      child: ClipOval(
                        child: Image.asset(
                          'assets/images/body_labs_logo.png',
                          fit: BoxFit.cover,
                        ),
                      ),
                    )
                        .animate()
                        .scale(
                          begin: const Offset(0.75, 0.75),
                          end: const Offset(1.0, 1.0),
                          duration: 750.ms,
                          curve: Curves.easeOutBack,
                        )
                        .fadeIn(duration: 500.ms),
                  ],
                ),
              ),
              const SizedBox(height: 28),
              Text(
                'BODY LABS',
                style: AppTheme.display(
                  size: 28,
                  color: AppColors.crimson,
                  letterSpacing: 4.5,
                ),
              )
                  .animate()
                  .fadeIn(delay: 250.ms, duration: 500.ms)
                  .slideY(begin: 0.25, end: 0),
              const SizedBox(height: 6),
              Text(
                'FITNESS NETWORK • EST 2021',
                style: AppTheme.mono(
                  size: 11.5,
                  color: AppColors.silver,
                  letterSpacing: 3.0,
                ),
              ).animate().fadeIn(delay: 450.ms, duration: 500.ms),
              const SizedBox(height: 36),
              SizedBox(
                width: 140,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: const LinearProgressIndicator(
                    minHeight: 3,
                    backgroundColor: AppColors.obsidianElevated,
                    valueColor: AlwaysStoppedAnimation<Color>(AppColors.crimson),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EnergyRingPainter extends CustomPainter {
  final double progress;
  _EnergyRingPainter(this.progress);

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 4;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final basePaint = Paint()
      ..color = AppColors.glassBorder.withValues(alpha: 0.45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawCircle(center, radius, basePaint);

    final arcPaint = Paint()
      ..shader = SweepGradient(
        startAngle: 0,
        endAngle: math.pi * 2,
        colors: [
          Colors.transparent,
          AppColors.crimson.withValues(alpha: 0.3),
          AppColors.crimson,
          AppColors.white,
        ],
        stops: const [0.0, 0.6, 0.9, 1.0],
        transform: GradientRotation(progress * math.pi * 2),
      ).createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 3.2;

    canvas.drawArc(rect, 0, math.pi * 2, false, arcPaint);
  }

  @override
  bool shouldRepaint(covariant _EnergyRingPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
