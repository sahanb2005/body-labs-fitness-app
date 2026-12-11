import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/models/models.dart';
import '../../core/network/api_client.dart';
import '../../core/providers/auth_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../shared/widgets/authorized_face_avatar.dart';
import '../../shared/widgets/glass_card.dart';
import 'client_detail_screen.dart';
import 'owner_shell.dart';

/// Month-End Unpaid / Overdue Visual Face Recognition Radar
/// Displays unpaid members with LARGE face images & register/card numbers
/// so the gym owner can visually recognize them and follow up on payments.
class OwnerUnpaidRadarTab extends ConsumerStatefulWidget {
  const OwnerUnpaidRadarTab({super.key});

  @override
  ConsumerState<OwnerUnpaidRadarTab> createState() => _OwnerUnpaidRadarTabState();
}

class _OwnerUnpaidRadarTabState extends ConsumerState<OwnerUnpaidRadarTab> {
  String _mode = 'all_unpaid'; // 'all_unpaid' | 'overdue_only'
  bool _loading = true;
  String? _error;
  List<UnpaidClientItem> _items = [];
  int _totalOutstanding = 0;
  String _monthText = '';

  @override
  void initState() {
    super.initState();
    _load();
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
        '/api/payments/unpaid',
        queryParameters: {
          'mode': _mode,
          if (branchId != null) 'branchId': branchId,
        },
      );
      final data = res.data as Map<String, dynamic>;
      if (mounted) {
        setState(() {
          _items = ((data['unpaidClients'] as List?) ?? [])
              .map((e) => UnpaidClientItem.fromJson(e as Map<String, dynamic>))
              .toList();
          _totalOutstanding = (data['totalOutstandingLkr'] as num?)?.toInt() ?? 0;
          _monthText = (data['billingMonthLabel'] as String?) ?? '';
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

  Future<void> _quickMarkPaid(UnpaidClientItem item) async {
    final now = DateTime.now();
    final targetMonth = item.unpaidMonths.isNotEmpty
        ? item.unpaidMonths.last
        : UnpaidMonthItem(year: now.year, month: now.month, label: monthLabel(now.year, now.month));
    String method = 'CASH';
    bool saving = false;

    final marked = await showModalBottomSheet<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    AuthorizedFaceAvatar(
                      imageUrl: item.faceImageUrl,
                      fullName: item.fullName,
                      size: 52,
                      ringColor: AppColors.crimson,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(item.fullName,
                              style: AppTheme.body(size: 16, weight: FontWeight.w700)),
                          Text(
                            '${item.cardNumber} • ${targetMonth.label}',
                            style: AppTheme.mono(size: 12, color: AppColors.cyan),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Text('PAYMENT METHOD', style: AppTheme.mono(size: 11, color: AppColors.silver)),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _methodChip(
                        'CASH',
                        Icons.payments_outlined,
                        method == 'CASH',
                        () => setModal(() => method = 'CASH'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _methodChip(
                        'CARD',
                        Icons.credit_card_rounded,
                        method == 'CARD',
                        () => setModal(() => method = 'CARD'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                ElevatedButton.icon(
                  onPressed: saving
                      ? null
                      : () async {
                          setModal(() => saving = true);
                          try {
                            final api = ref.read(apiClientProvider);
                            await api.dio.post('/api/payments/mark', data: {
                              'clientId': item.clientId,
                              'billingYear': targetMonth.year,
                              'billingMonth': targetMonth.month,
                              'method': method,
                              'amountLkr': item.monthlyFeeLkr,
                            });
                            HapticFeedback.heavyImpact();
                            if (ctx.mounted) Navigator.of(ctx).pop(true);
                          } catch (e) {
                            setModal(() => saving = false);
                            if (ctx.mounted) {
                              ScaffoldMessenger.of(ctx).showSnackBar(
                                SnackBar(content: Text(ApiClient.extractError(e))),
                              );
                            }
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.emerald,
                    foregroundColor: AppColors.voidBlack,
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  icon: saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.verified_rounded),
                  label: Text(
                    'MARK PAID • ${formatLkr(item.monthlyFeeLkr)}',
                    style: AppTheme.display(size: 12, color: AppColors.voidBlack),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (marked == true) {
      ref.read(ownerRefreshCounterProvider.notifier).state++;
      _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${item.fullName} marked PAID for ${targetMonth.label}')),
        );
      }
    }
  }

  Widget _methodChip(String label, IconData icon, bool active, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          color: active ? AppColors.crimson.withValues(alpha: 0.2) : AppColors.obsidianCard,
          border: Border.all(color: active ? AppColors.crimson : AppColors.glassBorder),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 18, color: active ? AppColors.crimson : AppColors.silver),
            const SizedBox(width: 8),
            Text(
              label,
              style: AppTheme.display(
                size: 12,
                color: active ? AppColors.white : AppColors.silver,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _sendWhatsAppReminder(UnpaidClientItem item) async {
    final digits = item.phone.replaceAll(RegExp(r'[^0-9]'), '');
    final intlPhone = digits.startsWith('0')
        ? '94${digits.substring(1)}'
        : (digits.startsWith('94') ? digits : '94$digits');
    final monthsText = item.unpaidMonths.isNotEmpty
        ? item.unpaidMonths.map((m) => m.label).join(', ')
        : _monthText;
    final msg =
        'Hi ${item.fullName}, friendly reminder from BODY LABS FITNESS NETWORK (${item.branchName}). '
        'Your monthly membership (Card: ${item.cardNumber}) for $monthsText is pending '
        '(${formatLkr(item.totalDueLkr)}). You can pay at the gym desk or online via the Body Labs app. Thank you!';
    final uri = Uri.parse('https://wa.me/$intlPhone?text=${Uri.encodeComponent(msg)}');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open WhatsApp on this device')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(ownerRefreshCounterProvider, (_, __) => _load());
    ref.listen<String?>(
      authProvider.select((s) => s.selectedBranchId),
      (_, __) => _load(),
    );

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
          child: GlassCard(
            padding: const EdgeInsets.all(14),
            glowColor: _items.isNotEmpty ? AppColors.crimson : AppColors.emerald,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.radar_rounded,
                      color: _items.isNotEmpty ? AppColors.crimson : AppColors.emerald,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'UNPAID FACE RADAR',
                        style: AppTheme.display(
                          size: 13.5,
                          color: _items.isNotEmpty ? AppColors.crimson : AppColors.emerald,
                        ),
                      ),
                    ),
                    Text(
                      _monthText.toUpperCase(),
                      style: AppTheme.mono(size: 11, color: AppColors.silver),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '${_items.length} unpaid members • Outstanding: ${formatLkr(_totalOutstanding)}',
                  style: AppTheme.body(size: 12.5, color: AppColors.white, weight: FontWeight.w600),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    _modeButton('Unpaid This Month', 'all_unpaid'),
                    const SizedBox(width: 8),
                    _modeButton('Past Due / Overdue', 'overdue_only'),
                  ],
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator(color: AppColors.crimson))
              : _error != null
                  ? Center(child: Text(_error!, style: AppTheme.body(color: AppColors.crimson)))
                  : _items.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(28),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.verified_rounded,
                                    size: 56, color: AppColors.emerald),
                                const SizedBox(height: 12),
                                Text(
                                  'ALL CLEAR!',
                                  style: AppTheme.display(size: 18, color: AppColors.emerald),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Every active member in this filter is up to date on payments.',
                                  textAlign: TextAlign.center,
                                  style: AppTheme.body(color: AppColors.silver),
                                ),
                              ],
                            ),
                          ),
                        )
                      : RefreshIndicator(
                          color: AppColors.crimson,
                          onRefresh: _load,
                          child: GridView.builder(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
                            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 2,
                              crossAxisSpacing: 12,
                              mainAxisSpacing: 12,
                              childAspectRatio: 0.66,
                            ),
                            itemCount: _items.length,
                            itemBuilder: (ctx, i) {
                              final item = _items[i];
                              return _UnpaidFaceCard(
                                item: item,
                                onOpenProfile: () async {
                                  await Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) => ClientDetailScreen(
                                        clientId: item.clientId,
                                        heroTag: 'unpaid_face_${item.clientId}',
                                      ),
                                    ),
                                  );
                                  _load();
                                },
                                onMarkPaid: () => _quickMarkPaid(item),
                                onCall: () async {
                                  final uri = Uri(scheme: 'tel', path: item.phone);
                                  if (await canLaunchUrl(uri)) {
                                    await launchUrl(uri);
                                  }
                                },
                                onWhatsApp: () => _sendWhatsAppReminder(item),
                              ).animate().fadeIn(delay: (50 * i).ms).scale(
                                    begin: const Offset(0.95, 0.95),
                                    end: const Offset(1, 1),
                                    duration: 260.ms,
                                  );
                            },
                          ),
                        ),
        ),
      ],
    );
  }

  Widget _modeButton(String label, String value) {
    final active = _mode == value;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          if (_mode != value) {
            setState(() => _mode = value);
            _load();
          }
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            color: active ? AppColors.crimson : AppColors.voidBlack.withValues(alpha: 0.6),
            border: Border.all(
              color: active ? AppColors.crimson : AppColors.glassBorder,
            ),
          ),
          child: Center(
            child: Text(
              label,
              style: AppTheme.body(
                size: 11.5,
                weight: FontWeight.w700,
                color: active ? AppColors.white : AppColors.silver,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _UnpaidFaceCard extends StatelessWidget {
  final UnpaidClientItem item;
  final VoidCallback onOpenProfile;
  final VoidCallback onMarkPaid;
  final VoidCallback onCall;
  final VoidCallback onWhatsApp;

  const _UnpaidFaceCard({
    required this.item,
    required this.onOpenProfile,
    required this.onMarkPaid,
    required this.onCall,
    required this.onWhatsApp,
  });

  @override
  Widget build(BuildContext context) {
    final severe = item.unpaidMonthsCount >= 2 || item.isPastDue;
    final accent = severe ? AppColors.crimson : AppColors.amber;

    return GlassCard(
      onTap: onOpenProfile,
      padding: const EdgeInsets.all(10),
      glowColor: accent,
      borderRadius: 20,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Large Face Recognition Portrait with Card Number & Overdue Badge
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                Center(
                  child: AuthorizedFaceAvatar(
                    imageUrl: item.faceImageUrl,
                    fullName: item.fullName,
                    size: 116,
                    ringColor: accent,
                    pulseRing: severe,
                    borderRadius: 18,
                    heroTag: 'unpaid_face_${item.clientId}',
                  ),
                ),
                Positioned(
                  top: 0,
                  right: 0,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      color: accent,
                    ),
                    child: Text(
                      '${item.unpaidMonthsCount} MO DUE',
                      style: AppTheme.mono(size: 9.5, color: AppColors.white),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              color: AppColors.voidBlack.withValues(alpha: 0.75),
              border: Border.all(color: AppColors.cyan.withValues(alpha: 0.5)),
            ),
            child: Text(
              item.cardNumber,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.mono(size: 11.5, color: AppColors.cyan),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            item.fullName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: AppTheme.body(size: 13.5, weight: FontWeight.w700),
          ),
          Text(
            formatLkr(item.totalDueLkr),
            textAlign: TextAlign.center,
            style: AppTheme.mono(size: 11.5, color: accent),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 34,
                  child: ElevatedButton(
                    onPressed: onMarkPaid,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.emerald,
                      foregroundColor: AppColors.voidBlack,
                      padding: EdgeInsets.zero,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: Text(
                      'MARK PAID',
                      style: AppTheme.display(size: 9.5, color: AppColors.voidBlack),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              SizedBox(
                width: 34,
                height: 34,
                child: IconButton(
                  tooltip: 'WhatsApp Reminder',
                  onPressed: onWhatsApp,
                  padding: EdgeInsets.zero,
                  style: IconButton.styleFrom(
                    backgroundColor: AppColors.emerald.withValues(alpha: 0.16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                      side: BorderSide(color: AppColors.emerald.withValues(alpha: 0.5)),
                    ),
                  ),
                  icon: const Icon(Icons.chat_rounded, size: 15, color: AppColors.emerald),
                ),
              ),
              const SizedBox(width: 5),
              SizedBox(
                width: 34,
                height: 34,
                child: IconButton(
                  tooltip: 'Call Member',
                  onPressed: onCall,
                  padding: EdgeInsets.zero,
                  style: IconButton.styleFrom(
                    backgroundColor: AppColors.obsidianElevated,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                      side: const BorderSide(color: AppColors.glassBorder),
                    ),
                  ),
                  icon: const Icon(Icons.call_rounded, size: 15, color: AppColors.white),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
