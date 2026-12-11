import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/models/models.dart';
import '../../core/network/api_client.dart';
import '../../core/providers/auth_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../shared/widgets/glass_card.dart';
import '../../shared/widgets/holographic_member_pass.dart';
import '../../shared/widgets/neon_button.dart';
import 'client_shell.dart';

class ClientHomeTab extends ConsumerStatefulWidget {
  final VoidCallback onGoToPayments;
  final VoidCallback onGoToCoaches;
  final VoidCallback onGoToEvents;

  const ClientHomeTab({
    super.key,
    required this.onGoToPayments,
    required this.onGoToCoaches,
    required this.onGoToEvents,
  });

  @override
  ConsumerState<ClientHomeTab> createState() => _ClientHomeTabState();
}

class _ClientHomeTabState extends ConsumerState<ClientHomeTab> {
  bool _loading = true;
  bool _currentMonthPaid = false;
  int _unpaidCount = 0;
  int _paidCount = 0;
  int _bookingsCount = 0;
  List<GymEventModel> _events = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final api = ref.read(apiClientProvider);
      final results = await Future.wait([
        api.dio.get('/api/payments/my'),
        api.dio.get('/api/coaches/bookings/my'),
        api.dio.get('/api/events'),
      ]);
      final payData = results[0].data as Map<String, dynamic>;
      final bookings = (results[1].data['bookings'] as List?) ?? [];
      final events = ((results[2].data['events'] as List?) ?? [])
          .map((e) => GymEventModel.fromJson(e as Map<String, dynamic>))
          .toList();

      if (mounted) {
        setState(() {
          _currentMonthPaid = (payData['currentMonthPaid'] as bool?) ?? false;
          _unpaidCount = ((payData['unpaidMonths'] as List?) ?? []).length;
          _paidCount = ((payData['payments'] as List?) ?? [])
              .where((p) => (p as Map)['status'] == 'PAID')
              .length;
          _bookingsCount = bookings.where((b) => (b as Map)['status'] == 'CONFIRMED').length;
          _events = events;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(clientRefreshCounterProvider, (_, __) => _load());
    final profile = ref.watch(authProvider).clientProfile;

    if (profile == null) {
      return const Center(child: CircularProgressIndicator(color: AppColors.crimson));
    }

    return RefreshIndicator(
      color: AppColors.crimson,
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
        children: [
          HolographicMemberPass(
            fullName: profile.fullName,
            cardNumber: profile.cardNumber,
            branchName: profile.branch?.name ?? 'Body Labs Branch',
            branchCode: profile.branch?.code ?? 'BL',
            faceImageUrl: profile.faceImageUrl,
            isPaidCurrentMonth: _currentMonthPaid,
            monthlyFeeLkr: profile.monthlyFeeLkr,
          ).animate().fadeIn(duration: 400.ms).slideY(begin: 0.05, end: 0),
          const SizedBox(height: 14),

          if (!_loading && !_currentMonthPaid)
            GlassCard(
              glowColor: AppColors.crimson,
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.bolt_rounded, color: AppColors.crimson),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'MONTHLY MEMBERSHIP DUE',
                          style: AppTheme.display(size: 12.5, color: AppColors.crimson),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'You have $_unpaidCount unpaid billing month(s). Pay securely online via PayHere in seconds.',
                    style: AppTheme.body(size: 12.5, color: AppColors.silver),
                  ),
                  const SizedBox(height: 12),
                  NeonButton(
                    label: 'Pay Monthly Fee Online (${formatLkr(profile.monthlyFeeLkr)})',
                    icon: Icons.credit_score_rounded,
                    onPressed: widget.onGoToPayments,
                  ),
                ],
              ),
            ).animate().fadeIn(delay: 120.ms),
          if (!_loading && !_currentMonthPaid) const SizedBox(height: 14),

          // Quick Metrics
          Row(
            children: [
              Expanded(
                child: GlassCard(
                  onTap: widget.onGoToPayments,
                  glowColor: AppColors.emerald,
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.receipt_long_rounded, color: AppColors.emerald, size: 22),
                      const SizedBox(height: 10),
                      Text('$_paidCount', style: AppTheme.display(size: 22)),
                      Text('MONTHS PAID', style: AppTheme.mono(size: 10, color: AppColors.emerald)),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: GlassCard(
                  onTap: widget.onGoToCoaches,
                  glowColor: AppColors.cyan,
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.sports_gymnastics_rounded, color: AppColors.cyan, size: 22),
                      const SizedBox(height: 10),
                      Text('$_bookingsCount', style: AppTheme.display(size: 22)),
                      Text('COACH SESSIONS', style: AppTheme.mono(size: 10, color: AppColors.cyan)),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),

          // Special Events Spotlight
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('UPCOMING SPECIAL EVENTS', style: AppTheme.display(size: 13)),
              TextButton(
                onPressed: widget.onGoToEvents,
                child: Text('View All', style: AppTheme.body(color: AppColors.crimson, size: 12.5)),
              ),
            ],
          ),
          if (_events.isEmpty)
            GlassCard(
              child: Text(
                'No upcoming gym events announced yet. Stay tuned!',
                style: AppTheme.body(color: AppColors.silver),
              ),
            )
          else
            ..._events.take(2).map(
                  (ev) => GlassCard(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(15),
                    glowColor: AppColors.crimson,
                    onTap: widget.onGoToEvents,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              ev.category.replaceAll('_', ' '),
                              style: AppTheme.mono(size: 10, color: AppColors.crimson),
                            ),
                            const Spacer(),
                            Text(
                              formatDateShort(ev.eventDate),
                              style: AppTheme.mono(size: 11, color: AppColors.amber),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(ev.title, style: AppTheme.display(size: 14)),
                        const SizedBox(height: 4),
                        Text(
                          ev.description,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.body(size: 12.5, color: AppColors.silver),
                        ),
                      ],
                    ),
                  ),
                ),
        ],
      ),
    );
  }
}
