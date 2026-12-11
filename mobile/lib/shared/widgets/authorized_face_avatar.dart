import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';

class AuthorizedFaceAvatar extends ConsumerWidget {
  final String? imageUrl;
  final String fullName;
  final double size;
  final Color ringColor;
  final bool pulseRing;
  final String? heroTag;
  final double borderRadius;

  const AuthorizedFaceAvatar({
    super.key,
    required this.imageUrl,
    required this.fullName,
    this.size = 56,
    this.ringColor = AppColors.glassBorder,
    this.pulseRing = false,
    this.heroTag,
    this.borderRadius = 999,
  });

  String _initials() {
    final parts = fullName.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    if (parts.isEmpty) return 'BL';
    if (parts.length == 1) return parts.first.substring(0, parts.first.length >= 2 ? 2 : 1).toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final api = ref.watch(apiClientProvider);
    final resolvedUrl = api.resolveMediaUrl(imageUrl);
    final token = api.cachedAccessToken;

    Widget avatarContent;
    if (resolvedUrl.isNotEmpty && token != null && token.isNotEmpty) {
      avatarContent = Image.network(
        resolvedUrl,
        width: size,
        height: size,
        fit: BoxFit.cover,
        headers: {'Authorization': 'Bearer $token'},
        errorBuilder: (_, __, ___) => _fallback(),
        loadingBuilder: (ctx, child, progress) {
          if (progress == null) return child;
          return Container(
            width: size,
            height: size,
            color: AppColors.obsidianElevated,
            child: const Center(
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.crimson,
                ),
              ),
            ),
          );
        },
      );
    } else {
      avatarContent = _fallback();
    }

    Widget framed = Container(
      width: size + 6,
      height: size + 6,
      padding: const EdgeInsets.all(2.5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(color: ringColor, width: 2),
        boxShadow: [
          if (pulseRing)
            BoxShadow(
              color: ringColor.withValues(alpha: 0.45),
              blurRadius: 14,
              spreadRadius: 1,
            ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius == 999 ? 999 : borderRadius - 2),
        child: avatarContent,
      ),
    );

    if (pulseRing) {
      framed = framed
          .animate(onPlay: (c) => c.repeat(reverse: true))
          .scale(
            begin: const Offset(1.0, 1.0),
            end: const Offset(1.03, 1.03),
            duration: 1200.ms,
            curve: Curves.easeInOut,
          );
    }

    if (heroTag != null) {
      return Hero(tag: heroTag!, child: framed);
    }
    return framed;
  }

  Widget _fallback() {
    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.obsidianElevated, AppColors.carbonSurface],
        ),
      ),
      child: Center(
        child: Text(
          _initials(),
          style: AppTheme.display(
            size: size * 0.3,
            color: AppColors.white,
          ),
        ),
      ),
    );
  }
}
