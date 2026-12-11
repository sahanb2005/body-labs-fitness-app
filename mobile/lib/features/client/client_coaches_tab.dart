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

class ClientCoachesTab extends ConsumerStatefulWidget {
  const ClientCoachesTab({super.key});

  @override
  ConsumerState<ClientCoachesTab> createState() => _ClientCoachesTabState();
}

class _ClientCoachesTabState extends ConsumerState<ClientCoachesTab> {
  int _segment = 0; // 0 = Browse Packages, 1 = My Bookings
  List<CoachModel> _coaches = [];
  List<CoachBookingModel> _bookings = [];
  bool _loading = true;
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
      final results = await Future.wait([
        api.dio.get('/api/coaches'),
        api.dio.get('/api/coaches/bookings/my'),
      ]);
      if (mounted) {
        setState(() {
          _coaches = ((results[0].data['coaches'] as List?) ?? [])
              .map((e) => CoachModel.fromJson(e as Map<String, dynamic>))
              .toList();
          _bookings = ((results[1].data['bookings'] as List?) ?? [])
              .map((e) => CoachBookingModel.fromJson(e as Map<String, dynamic>))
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

  Future<void> _openBookingSheet(CoachModel coach, CoachPackageModel pkg) async {
    final openSlots = coach.slots.where((s) => !s.isBooked).toList();
    if (openSlots.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No available dates open for this coach right now.')),
      );
      return;
    }

    String? selectedSlotId = openSlots.first.id;
    final notesCtrl = TextEditingController();
    bool initiating = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('BOOK COACH SESSION', style: AppTheme.display(size: 16)),
                const SizedBox(height: 6),
                Text('${pkg.title} • ${coach.name}',
                    style: AppTheme.body(size: 13.5, color: AppColors.cyan, weight: FontWeight.w600)),
                Text('${pkg.sessionsCount} session(s) • ${formatLkr(pkg.priceLkr)}',
                    style: AppTheme.mono(size: 12, color: AppColors.emerald)),
                const SizedBox(height: 16),
                Text('SELECT AVAILABLE DATE & TIME',
                    style: AppTheme.mono(size: 11, color: AppColors.silver)),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: openSlots.map((slot) {
                    final active = selectedSlotId == slot.id;
                    return GestureDetector(
                      onTap: () => setModal(() => selectedSlotId = slot.id),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          color: active
                              ? AppColors.crimson.withValues(alpha: 0.22)
                              : AppColors.obsidianCard,
                          border: Border.all(
                            color: active ? AppColors.crimson : AppColors.glassBorder,
                          ),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(slot.slotDate,
                                style: AppTheme.mono(
                                    size: 11,
                                    color: active ? AppColors.white : AppColors.cyan)),
                            Text('${slot.startTime} - ${slot.endTime}',
                                style: AppTheme.body(
                                    size: 11,
                                    color: active ? AppColors.white : AppColors.silver)),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: notesCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Fitness Goal / Notes for Coach (Optional)',
                  ),
                ),
                const SizedBox(height: 18),
                NeonButton(
                  label: 'Pay & Lock Slot (${formatLkr(pkg.priceLkr)})',
                  icon: Icons.event_available_rounded,
                  loading: initiating,
                  onPressed: () async {
                    if (selectedSlotId == null) return;
                    setModal(() => initiating = true);
                    try {
                      final api = ref.read(apiClientProvider);
                      final res = await api.dio.post('/api/coaches/bookings/initiate', data: {
                        'packageId': pkg.id,
                        'slotId': selectedSlotId,
                        if (notesCtrl.text.trim().isNotEmpty) 'notes': notesCtrl.text.trim(),
                      });
                      final bookingId = res.data['booking']['id'] as String;
                      final checkout = PayHereCheckoutData.fromJson(
                          res.data['checkout'] as Map<String, dynamic>);

                      if (!ctx.mounted) return;
                      Navigator.of(ctx).pop();
                      if (!mounted) return;

                      final paid = await showPayHereCheckoutSheet(context, ref, checkout: checkout);
                      if (!paid) {
                        // Release reserved slot cleanly if user cancels checkout
                        try {
                          await api.dio.post('/api/coaches/bookings/$bookingId/cancel');
                        } catch (_) {}
                      } else {
                        ref.read(clientRefreshCounterProvider.notifier).state++;
                      }
                      _load();
                    } catch (e) {
                      setModal(() => initiating = false);
                      if (ctx.mounted) {
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          SnackBar(content: Text(ApiClient.extractError(e))),
                        );
                      }
                    }
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(clientRefreshCounterProvider, (_, __) => _load());

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
          child: Row(
            children: [
              Expanded(child: _segBtn('Coach Packages', 0)),
              const SizedBox(width: 8),
              Expanded(child: _segBtn('My Bookings (${_bookings.length})', 1)),
            ],
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator(color: AppColors.crimson))
              : _error != null
                  ? Center(child: Text(_error!, style: AppTheme.body(color: AppColors.crimson)))
                  : RefreshIndicator(
                      color: AppColors.crimson,
                      onRefresh: _load,
                      child: _segment == 0 ? _buildPackages() : _buildMyBookings(),
                    ),
        ),
      ],
    );
  }

  Widget _segBtn(String label, int index) {
    final active = _segment == index;
    return GestureDetector(
      onTap: () => setState(() => _segment = index),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: active ? AppColors.crimson : AppColors.obsidianCard,
          border: Border.all(color: active ? AppColors.crimson : AppColors.glassBorder),
        ),
        child: Center(
          child: Text(
            label,
            style: AppTheme.body(
              size: 12,
              weight: FontWeight.w700,
              color: active ? AppColors.white : AppColors.silver,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPackages() {
    if (_coaches.isEmpty) {
      return Center(
        child: Text('No coaches published for your branch yet.',
            style: AppTheme.body(color: AppColors.silver)),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
      itemCount: _coaches.length,
      itemBuilder: (ctx, i) {
        final coach = _coaches[i];
        final openSlotsCount = coach.slots.where((s) => !s.isBooked).length;
        return GlassCard(
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.all(16),
          glowColor: AppColors.cyan,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 50,
                    height: 50,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      color: AppColors.cyan.withValues(alpha: 0.14),
                      border: Border.all(color: AppColors.cyan),
                    ),
                    child: const Icon(Icons.fitness_center_rounded, color: AppColors.cyan),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(coach.name, style: AppTheme.body(size: 15.5, weight: FontWeight.w700)),
                        Text(coach.specialty,
                            style: AppTheme.body(size: 12, color: AppColors.cyan)),
                        Text(
                          '${coach.experienceYears} yrs exp • $openSlotsCount available date(s)',
                          style: AppTheme.mono(size: 10.5, color: AppColors.emerald),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(coach.bio, style: AppTheme.body(size: 12.5, color: AppColors.silver)),
              const SizedBox(height: 12),
              ...coach.packages.map(
                (pkg) => Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(13),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    color: AppColors.voidBlack.withValues(alpha: 0.65),
                    border: Border.all(color: AppColors.glassBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(pkg.title,
                                style: AppTheme.body(size: 14, weight: FontWeight.w700)),
                          ),
                          Text(formatLkr(pkg.priceLkr),
                              style: AppTheme.mono(size: 13.5, color: AppColors.emerald)),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(pkg.description,
                          style: AppTheme.body(size: 12, color: AppColors.silver)),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Text('${pkg.sessionsCount} session(s) • ${pkg.durationMinutes} min',
                              style: AppTheme.mono(size: 10.5, color: AppColors.slate)),
                          const Spacer(),
                          ElevatedButton(
                            onPressed: openSlotsCount == 0
                                ? null
                                : () => _openBookingSheet(coach, pkg),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.crimson,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            child: Text('BOOK & PAY', style: AppTheme.display(size: 10.5)),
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
      },
    );
  }

  Widget _buildMyBookings() {
    if (_bookings.isEmpty) {
      return Center(
        child: Text('You have not booked any coach sessions yet.',
            style: AppTheme.body(color: AppColors.silver)),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
      itemCount: _bookings.length,
      itemBuilder: (ctx, i) {
        final b = _bookings[i];
        final confirmed = b.status == 'CONFIRMED';
        final color = confirmed ? AppColors.emerald : AppColors.amber;
        return GlassCard(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(15),
          glowColor: confirmed ? AppColors.emerald : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(b.packageTitle,
                        style: AppTheme.body(size: 14.5, weight: FontWeight.w700)),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      color: color.withValues(alpha: 0.16),
                    ),
                    child: Text(b.status, style: AppTheme.mono(size: 10, color: color)),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(b.coachName, style: AppTheme.body(size: 13, color: AppColors.silver)),
              const SizedBox(height: 4),
              Row(
                children: [
                  const Icon(Icons.calendar_today_rounded, size: 14, color: AppColors.cyan),
                  const SizedBox(width: 6),
                  Text('${b.slotDate}  •  ${b.startTime} - ${b.endTime}',
                      style: AppTheme.mono(size: 12, color: AppColors.cyan)),
                  const Spacer(),
                  Text(formatLkr(b.amountLkr),
                      style: AppTheme.mono(size: 12.5, color: AppColors.emerald)),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
