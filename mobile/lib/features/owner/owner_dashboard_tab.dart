import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/models/models.dart';
import '../../core/network/api_client.dart';
import '../../core/providers/auth_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../shared/widgets/authorized_face_avatar.dart';
import '../../shared/widgets/glass_card.dart';
import 'client_detail_screen.dart';
import 'owner_shell.dart';

class OwnerDashboardTab extends ConsumerStatefulWidget {
  final VoidCallback onOpenUnpaidTab;
  final VoidCallback onOpenRegisterClient;
  final VoidCallback onOpenBranches;

  const OwnerDashboardTab({
    super.key,
    required this.onOpenUnpaidTab,
    required this.onOpenRegisterClient,
    required this.onOpenBranches,
  });

  @override
  ConsumerState<OwnerDashboardTab> createState() => _OwnerDashboardTabState();
}

class _OwnerDashboardTabState extends ConsumerState<OwnerDashboardTab> {
  final _cardSearchCtrl = TextEditingController();
  DashboardData? _data;
  bool _loading = true;
  bool _searchingCard = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _cardSearchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = ref.read(apiClientProvider);
      final branchId = ref.read(authProvider).selectedBranchId;
      final res = await api.dio.get(
        '/api/branches/dashboard',
        queryParameters: {
          if (branchId != null) 'branchId': branchId,
        },
      );
      if (mounted) {
        setState(() {
          _data = DashboardData.fromJson(res.data as Map<String, dynamic>);
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = ApiClient.extractError(e);
          _loading = false;
        });
      }
    }
  }

  Future<void> _quickCardLookup() async {
    final query = _cardSearchCtrl.text.trim();
    if (query.isEmpty) return;
    setState(() => _searchingCard = true);
    try {
      final api = ref.read(apiClientProvider);
      // Try exact card lookup first; fallback to search query
      try {
        final res = await api.dio.get('/api/clients/by-card/${Uri.encodeComponent(query)}');
        final detail = ClientDetail.fromJson(res.data['client'] as Map<String, dynamic>);
        if (!mounted) return;
        await Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => ClientDetailScreen(clientId: detail.id)),
        );
        _load();
        return;
      } catch (_) {
        final searchRes = await api.dio.get('/api/clients', queryParameters: {'q': query});
        final list = ((searchRes.data['clients'] as List?) ?? [])
            .map((e) => ClientSummary.fromJson(e as Map<String, dynamic>))
            .toList();
        if (list.isNotEmpty && mounted) {
          await Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => ClientDetailScreen(clientId: list.first.id)),
          );
          _load();
          return;
        }
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No member found for "$query"')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(ApiClient.extractError(e))),
        );
      }
    } finally {
      if (mounted) setState(() => _searchingCard = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(ownerRefreshCounterProvider, (_, __) => _load());
    ref.listen<String?>(
      authProvider.select((s) => s.selectedBranchId),
      (_, __) => _load(),
    );

    if (_loading && _data == null) {
      return const Center(child: CircularProgressIndicator(color: AppColors.crimson));
    }
    if (_error != null && _data == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, style: AppTheme.body(color: AppColors.crimson)),
              const SizedBox(height: 12),
              ElevatedButton(onPressed: _load, child: const Text('Retry')),
            ],
          ),
        ),
      );
    }

    final d = _data!;

    return RefreshIndicator(
      color: AppColors.crimson,
      backgroundColor: AppColors.obsidianElevated,
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
        children: [
          // Quick Card Number Search Bar (Instant Desk Payment Marking!)
          GlassCard(
            padding: const EdgeInsets.all(16),
            glowColor: AppColors.crimson,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.qr_code_scanner_rounded,
                        color: AppColors.crimson, size: 19),
                    const SizedBox(width: 8),
                    Text(
                      'INSTANT CARD NUMBER LOOKUP',
                      style: AppTheme.display(size: 12, color: AppColors.crimson),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Search client card number to verify face, view history & mark monthly Cash/Card payment.',
                  style: AppTheme.body(size: 12, color: AppColors.silver),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _cardSearchCtrl,
                        textCapitalization: TextCapitalization.characters,
                        onSubmitted: (_) => _quickCardLookup(),
                        decoration: const InputDecoration(
                          hintText: 'e.g. BL-CMB-0003',
                          prefixIcon: Icon(Icons.badge_outlined, size: 20),
                          contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      height: 50,
                      width: 54,
                      child: ElevatedButton(
                        onPressed: _searchingCard ? null : _quickCardLookup,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.crimson,
                          padding: EdgeInsets.zero,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: _searchingCard
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.search_rounded, color: Colors.white),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ).animate().fadeIn(duration: 300.ms).slideY(begin: 0.06, end: 0),
          const SizedBox(height: 14),

          // Hero Revenue + Collection Rate Card
          GlassCard(
            padding: const EdgeInsets.all(18),
            glowColor: AppColors.emerald,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      monthLabel(d.billingYear, d.billingMonth).toUpperCase(),
                      style: AppTheme.mono(size: 11.5, color: AppColors.silver),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        color: AppColors.emerald.withValues(alpha: 0.16),
                      ),
                      child: Text(
                        '${d.collectionRatePercent}% COLLECTED',
                        style: AppTheme.mono(size: 11, color: AppColors.emerald),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  formatLkr(d.totalRevenueLkr),
                  style: AppTheme.display(size: 26, color: AppColors.white),
                ),
                const SizedBox(height: 6),
                Text(
                  'This month pending: ${formatLkr(d.pendingRevenueLkr)} (${d.unpaidCount} unpaid • tap Unpaid tab for total arrears)',
                  style: AppTheme.body(size: 12.5, color: AppColors.silver),
                ),
                const SizedBox(height: 14),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: d.collectionRatePercent / 100.0,
                    minHeight: 7,
                    backgroundColor: AppColors.voidBlack,
                    valueColor: const AlwaysStoppedAnimation<Color>(AppColors.emerald),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    _miniChannel('CASH', formatLkr(d.cashLkr), AppColors.emerald),
                    const SizedBox(width: 8),
                    _miniChannel('CARD', formatLkr(d.cardLkr), AppColors.cyan),
                    const SizedBox(width: 8),
                    _miniChannel('ONLINE', formatLkr(d.onlineLkr), AppColors.amber),
                  ],
                ),
              ],
            ),
          ).animate().fadeIn(delay: 90.ms),
          const SizedBox(height: 14),

          // 2x2 Futuristic KPI Grid
          Row(
            children: [
              Expanded(
                child: _kpiTile(
                  label: 'ACTIVE MEMBERS',
                  value: '${d.activeClients}',
                  sub: '${d.paidCount} paid this month',
                  icon: Icons.groups_rounded,
                  color: AppColors.cyan,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _kpiTile(
                  label: 'UNPAID RADAR',
                  value: '${d.unpaidCount}',
                  sub: 'Tap to inspect faces',
                  icon: Icons.warning_amber_rounded,
                  color: d.unpaidCount > 0 ? AppColors.crimson : AppColors.emerald,
                  onTap: widget.onOpenUnpaidTab,
                ),
              ),
            ],
          ).animate().fadeIn(delay: 150.ms),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _kpiTile(
                  label: 'COACH BOOKINGS',
                  value: '${d.confirmedCoachBookings}',
                  sub: 'Confirmed sessions',
                  icon: Icons.event_available_rounded,
                  color: AppColors.emerald,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _kpiTile(
                  label: 'GYM BRANCHES',
                  value: '${d.branchesCount}',
                  sub: 'Manage locations',
                  icon: Icons.storefront_rounded,
                  color: AppColors.amber,
                  onTap: widget.onOpenBranches,
                ),
              ),
            ],
          ).animate().fadeIn(delay: 200.ms),
          const SizedBox(height: 20),

          // Recent Payments Stream
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('RECENT PAYMENTS', style: AppTheme.display(size: 13)),
              Text(
                '${d.recentPayments.length} records',
                style: AppTheme.mono(size: 11, color: AppColors.silver),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (d.recentPayments.isEmpty)
            GlassCard(
              child: Text(
                'No payments recorded for this month yet.',
                style: AppTheme.body(color: AppColors.silver),
              ),
            )
          else
            ...d.recentPayments.map(
              (p) => GlassCard(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(13),
                onTap: p.clientId == null
                    ? null
                    : () async {
                        await Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => ClientDetailScreen(clientId: p.clientId!),
                          ),
                        );
                        _load();
                      },
                child: Row(
                  children: [
                    AuthorizedFaceAvatar(
                      imageUrl: p.clientFaceImageUrl,
                      fullName: p.clientName ?? 'Member',
                      size: 46,
                      ringColor: AppColors.emerald,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            p.clientName ?? 'Member',
                            style: AppTheme.body(size: 14, weight: FontWeight.w700),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${p.clientCardNumber ?? ''} • ${paymentMethodLabel(p.method)}',
                            style: AppTheme.mono(size: 11, color: AppColors.silver),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          formatLkr(p.amountLkr),
                          style: AppTheme.mono(
                            size: 13,
                            color: AppColors.emerald,
                            weight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          formatDateShort(p.paidAt),
                          style: AppTheme.body(size: 11, color: AppColors.slate),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _miniChannel(String label, String amount, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: AppColors.voidBlack.withValues(alpha: 0.65),
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: AppTheme.mono(size: 9.5, color: color)),
            const SizedBox(height: 3),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                amount,
                style: AppTheme.mono(size: 11, color: AppColors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _kpiTile({
    required String label,
    required String value,
    required String sub,
    required IconData icon,
    required Color color,
    VoidCallback? onTap,
  }) {
    return GlassCard(
      onTap: onTap,
      glowColor: color,
      padding: const EdgeInsets.all(15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Icon(icon, color: color, size: 22),
              if (onTap != null)
                Icon(Icons.arrow_forward_ios_rounded, size: 13, color: color),
            ],
          ),
          const SizedBox(height: 12),
          Text(value, style: AppTheme.display(size: 24, color: AppColors.white)),
          const SizedBox(height: 3),
          Text(label, style: AppTheme.mono(size: 10, color: color)),
          const SizedBox(height: 2),
          Text(
            sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTheme.body(size: 11.5, color: AppColors.silver),
          ),
        ],
      ),
    );
  }
}
