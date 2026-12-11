import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/models/models.dart';
import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../shared/widgets/glass_card.dart';
import '../../shared/widgets/neon_button.dart';
import '../../shared/widgets/payhere_checkout_sheet.dart';
import 'client_shell.dart';

class ClientPaymentsTab extends ConsumerStatefulWidget {
  const ClientPaymentsTab({super.key});

  @override
  ConsumerState<ClientPaymentsTab> createState() => _ClientPaymentsTabState();
}

class _ClientPaymentsTabState extends ConsumerState<ClientPaymentsTab> {
  bool _loading = true;
  bool _paying = false;
  int _selectedYear = DateTime.now().year;
  int _monthlyFeeLkr = 0;
  int _dueDay = 28;
  List<UnpaidMonthItem> _unpaidMonths = [];
  List<MonthMatrixItem> _matrix = [];
  List<PaymentRecord> _history = [];
  String? _error;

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
      final res = await api.dio.get(
        '/api/payments/my',
        queryParameters: {'year': _selectedYear},
      );
      final d = res.data as Map<String, dynamic>;
      if (mounted) {
        setState(() {
          _monthlyFeeLkr = (d['monthlyFeeLkr'] as num?)?.toInt() ?? 0;
          _dueDay = (d['monthEndDueDay'] as num?)?.toInt() ?? 28;
          _unpaidMonths = ((d['unpaidMonths'] as List?) ?? [])
              .map((e) => UnpaidMonthItem.fromJson(e as Map<String, dynamic>))
              .toList();
          _matrix = ((d['yearMatrix'] as List?) ?? [])
              .map((e) => MonthMatrixItem.fromJson(e as Map<String, dynamic>))
              .toList();
          _history = ((d['payments'] as List?) ?? [])
              .map((e) => PaymentRecord.fromJson(e as Map<String, dynamic>))
              .toList();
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

  Future<void> _payOnline(int year, int month) async {
    setState(() => _paying = true);
    try {
      final api = ref.read(apiClientProvider);
      final res = await api.dio.post('/api/payments/online/monthly/initiate', data: {
        'billingYear': year,
        'billingMonth': month,
      });
      final checkout =
          PayHereCheckoutData.fromJson(res.data['checkout'] as Map<String, dynamic>);
      if (!mounted) return;
      setState(() => _paying = false);
      final paid = await showPayHereCheckoutSheet(context, ref, checkout: checkout);
      if (paid) {
        ref.read(clientRefreshCounterProvider.notifier).state++;
        _load();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _paying = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(ApiClient.extractError(e))),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(clientRefreshCounterProvider, (_, __) => _load());

    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: AppColors.crimson));
    }
    if (_error != null) {
      return Center(child: Text(_error!, style: AppTheme.body(color: AppColors.crimson)));
    }

    return RefreshIndicator(
      color: AppColors.crimson,
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
        children: [
          // Unpaid Months Action Panel
          if (_unpaidMonths.isNotEmpty) ...[
            GlassCard(
              glowColor: AppColors.crimson,
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('DUE MONTHLY PAYMENTS',
                      style: AppTheme.display(size: 13, color: AppColors.crimson)),
                  const SizedBox(height: 4),
                  Text(
                    'Branch month-end due day: $_dueDay • Pay securely via PayHere online.',
                    style: AppTheme.body(size: 12, color: AppColors.silver),
                  ),
                  const SizedBox(height: 12),
                  ..._unpaidMonths.map(
                    (u) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: NeonButton(
                        label: 'Pay ${u.label} • ${formatLkr(_monthlyFeeLkr)}',
                        icon: Icons.bolt_rounded,
                        loading: _paying,
                        onPressed: () => _payOnline(u.year, u.month),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
          ] else ...[
            GlassCard(
              glowColor: AppColors.emerald,
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  const Icon(Icons.verified_rounded, color: AppColors.emerald, size: 32),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('MEMBERSHIP UP TO DATE',
                            style: AppTheme.display(size: 13, color: AppColors.emerald)),
                        Text(
                          'All monthly payments are cleared. Keep crushing your sessions!',
                          style: AppTheme.body(size: 12.5, color: AppColors.silver),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
          ],

          // Year Matrix
          Row(
            children: [
              Text('$_selectedYear MEMBERSHIP STATUS', style: AppTheme.display(size: 13)),
              const Spacer(),
              IconButton(
                onPressed: () {
                  setState(() => _selectedYear--);
                  _load();
                },
                icon: const Icon(Icons.chevron_left, color: AppColors.silver),
              ),
              Text('$_selectedYear', style: AppTheme.mono(size: 13, color: AppColors.cyan)),
              IconButton(
                onPressed: () {
                  setState(() => _selectedYear++);
                  _load();
                },
                icon: const Icon(Icons.chevron_right, color: AppColors.silver),
              ),
            ],
          ),
          const SizedBox(height: 8),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 4,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
              childAspectRatio: 1.25,
            ),
            itemCount: _matrix.length,
            itemBuilder: (_, idx) {
              final m = _matrix[idx];
              return GestureDetector(
                onTap: m.paid ? null : () => _payOnline(m.year, m.month),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    color: m.paid
                        ? AppColors.emerald.withValues(alpha: 0.16)
                        : AppColors.obsidianCard,
                    border: Border.all(
                      color: m.paid ? AppColors.emerald : AppColors.glassBorder,
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        kMonthShort[m.month - 1],
                        style: AppTheme.display(
                          size: 11.5,
                          color: m.paid ? AppColors.emerald : AppColors.silver,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Icon(
                        m.paid ? Icons.check_circle_rounded : Icons.payment_rounded,
                        size: 16,
                        color: m.paid ? AppColors.emerald : AppColors.slate,
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 22),

          Text('RECEIPTS & HISTORY', style: AppTheme.display(size: 13)),
          const SizedBox(height: 10),
          if (_history.isEmpty)
            GlassCard(
              child: Text('No payment records yet.', style: AppTheme.body(color: AppColors.silver)),
            )
          else
            ..._history.map(
              (p) => GlassCard(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Icon(
                      p.status == 'PAID' ? Icons.verified_rounded : Icons.hourglass_bottom_rounded,
                      color: p.status == 'PAID' ? AppColors.emerald : AppColors.amber,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(monthLabel(p.billingYear, p.billingMonth),
                              style: AppTheme.body(size: 14, weight: FontWeight.w700)),
                          Text('${paymentMethodLabel(p.method)} • ${p.receiptNo}',
                              style: AppTheme.mono(size: 10.5, color: AppColors.silver)),
                          if (p.paidAt != null)
                            Text(formatDateTimeShort(p.paidAt),
                                style: AppTheme.body(size: 11, color: AppColors.slate)),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(formatLkr(p.amountLkr),
                            style: AppTheme.mono(size: 13, color: AppColors.emerald)),
                        Text(p.status,
                            style: AppTheme.mono(
                                size: 10,
                                color: p.status == 'PAID' ? AppColors.emerald : AppColors.amber)),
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
}
