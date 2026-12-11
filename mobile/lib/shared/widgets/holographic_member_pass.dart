import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../../core/theme/app_theme.dart';
import 'authorized_face_avatar.dart';

class HolographicMemberPass extends StatefulWidget {
  final String fullName;
  final String cardNumber;
  final String branchName;
  final String branchCode;
  final String? faceImageUrl;
  final bool isPaidCurrentMonth;
  final int monthlyFeeLkr;

  const HolographicMemberPass({
    super.key,
    required this.fullName,
    required this.cardNumber,
    required this.branchName,
    required this.branchCode,
    required this.faceImageUrl,
    required this.isPaidCurrentMonth,
    required this.monthlyFeeLkr,
  });

  @override
  State<HolographicMemberPass> createState() => _HolographicMemberPassState();
}

class _HolographicMemberPassState extends State<HolographicMemberPass> {
  double _tiltX = 0;
  double _tiltY = 0;

  @override
  Widget build(BuildContext context) {
    final statusColor = widget.isPaidCurrentMonth ? AppColors.emerald : AppColors.crimson;

    return GestureDetector(
      onPanUpdate: (details) {
        setState(() {
          _tiltY = (_tiltY + details.delta.dx * 0.004).clamp(-0.14, 0.14);
          _tiltX = (_tiltX - details.delta.dy * 0.004).clamp(-0.14, 0.14);
        });
      },
      onPanEnd: (_) => setState(() {
        _tiltX = 0;
        _tiltY = 0;
      }),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        transformAlignment: Alignment.center,
        transform: Matrix4.identity()
          ..setEntry(3, 2, 0.0014)
          ..rotateX(_tiltX)
          ..rotateY(_tiltY),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(26),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              const Color(0xFF1D2230),
              const Color(0xFF0D0F15),
              widget.isPaidCurrentMonth
                  ? const Color(0xFF0A1D17)
                  : const Color(0xFF230B0E),
            ],
          ),
          border: Border.all(
            color: statusColor.withValues(alpha: 0.65),
            width: 1.4,
          ),
          boxShadow: [
            BoxShadow(
              color: statusColor.withValues(alpha: 0.24),
              blurRadius: 28,
              spreadRadius: -6,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(25),
          child: Stack(
            children: [
              // Subtle Body Labs emblem watermark
              Positioned(
                right: -28,
                bottom: -28,
                child: Opacity(
                  opacity: 0.08,
                  child: Image.asset(
                    'assets/images/body_labs_logo.png',
                    width: 165,
                    height: 165,
                    errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                  ),
                ),
              ),
              // Futuristic diagonal scan beam
              Positioned.fill(
                child: IgnorePointer(
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        stops: const [0.0, 0.45, 0.5, 0.55, 1.0],
                        colors: [
                          Colors.transparent,
                          Colors.transparent,
                          Colors.white.withValues(alpha: 0.06),
                          Colors.transparent,
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
              )
                  .animate(onPlay: (c) => c.repeat())
                  .shimmer(duration: 3200.ms, color: Colors.white.withValues(alpha: 0.07)),
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header strip
                    Row(
                      children: [
                        ClipOval(
                          child: Image.asset(
                            'assets/images/body_labs_logo.png',
                            width: 34,
                            height: 34,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => const Icon(
                              Icons.fitness_center,
                              color: AppColors.crimson,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'BODY LABS',
                                style: AppTheme.display(
                                  size: 13,
                                  color: AppColors.crimson,
                                  letterSpacing: 1.8,
                                ),
                              ),
                              Text(
                                'FITNESS NETWORK • EST 2021',
                                style: AppTheme.body(
                                  size: 9.5,
                                  color: AppColors.silver,
                                  weight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(20),
                            color: statusColor.withValues(alpha: 0.16),
                            border: Border.all(color: statusColor.withValues(alpha: 0.7)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: statusColor,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                widget.isPaidCurrentMonth ? 'ACTIVE' : 'PAYMENT DUE',
                                style: AppTheme.display(
                                  size: 9.5,
                                  color: statusColor,
                                  letterSpacing: 1.0,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    // Face + Identity
                    Row(
                      children: [
                        AuthorizedFaceAvatar(
                          imageUrl: widget.faceImageUrl,
                          fullName: widget.fullName,
                          size: 68,
                          ringColor: statusColor,
                          pulseRing: !widget.isPaidCurrentMonth,
                          borderRadius: 18,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.fullName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTheme.body(
                                  size: 18,
                                  weight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                widget.cardNumber,
                                style: AppTheme.mono(
                                  size: 15,
                                  color: AppColors.cyan,
                                  weight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${widget.branchName} (${widget.branchCode})',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTheme.body(size: 12, color: AppColors.silver),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        color: AppColors.voidBlack.withValues(alpha: 0.55),
                        border: Border.all(color: AppColors.glassBorder),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'DIGITAL ATHLETE PASS',
                            style: AppTheme.mono(size: 10.5, color: AppColors.silver),
                          ),
                          Text(
                            'LKR ${widget.monthlyFeeLkr} / MO',
                            style: AppTheme.mono(
                              size: 11.5,
                              color: AppColors.white,
                              weight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
