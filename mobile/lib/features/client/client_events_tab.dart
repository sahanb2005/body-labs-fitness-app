import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/models/models.dart';
import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../shared/widgets/glass_card.dart';
import '../../shared/widgets/neon_button.dart';
import 'client_shell.dart';

class ClientEventsTab extends ConsumerStatefulWidget {
  const ClientEventsTab({super.key});

  @override
  ConsumerState<ClientEventsTab> createState() => _ClientEventsTabState();
}

class _ClientEventsTabState extends ConsumerState<ClientEventsTab> {
  List<GymEventModel> _events = [];
  bool _loading = true;
  String? _togglingId;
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
      final res = await ref.read(apiClientProvider).dio.get('/api/events');
      if (mounted) {
        setState(() {
          _events = ((res.data['events'] as List?) ?? [])
              .map((e) => GymEventModel.fromJson(e as Map<String, dynamic>))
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

  Future<void> _toggleRsvp(GymEventModel ev) async {
    setState(() => _togglingId = ev.id);
    try {
      await ref.read(apiClientProvider).dio.post('/api/events/${ev.id}/rsvp');
      HapticFeedback.mediumImpact();
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(ApiClient.extractError(e))),
        );
      }
    } finally {
      if (mounted) setState(() => _togglingId = null);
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
    if (_events.isEmpty) {
      return Center(
        child: Text('No special events announced yet.',
            style: AppTheme.body(color: AppColors.silver)),
      );
    }

    return RefreshIndicator(
      color: AppColors.crimson,
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
        itemCount: _events.length,
        itemBuilder: (ctx, i) {
          final ev = _events[i];
          return GlassCard(
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.all(16),
            glowColor: ev.isGoing ? AppColors.emerald : AppColors.crimson,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (ev.bannerUrl != null) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Image.network(
                      ref.read(apiClientProvider).resolveMediaUrl(ev.bannerUrl),
                      height: 150,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      headers: {
                        if (ref.read(apiClientProvider).cachedAccessToken != null)
                          'Authorization':
                              'Bearer ${ref.read(apiClientProvider).cachedAccessToken}',
                      },
                      errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        color: AppColors.crimson.withValues(alpha: 0.16),
                        border: Border.all(color: AppColors.crimson.withValues(alpha: 0.6)),
                      ),
                      child: Text(
                        ev.category.replaceAll('_', ' '),
                        style: AppTheme.mono(size: 10, color: AppColors.crimson),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      ev.isNetworkWide ? 'ALL BRANCHES' : (ev.branchName ?? '').toUpperCase(),
                      style: AppTheme.mono(size: 10, color: AppColors.cyan),
                    ),
                    const Spacer(),
                    Text(
                      '${ev.rsvpCount} GOING',
                      style: AppTheme.mono(size: 10.5, color: AppColors.emerald),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(ev.title, style: AppTheme.display(size: 16)),
                const SizedBox(height: 6),
                Text(ev.description,
                    style: AppTheme.body(size: 13, color: AppColors.silver, height: 1.4)),
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Icon(Icons.event_rounded, size: 16, color: AppColors.amber),
                    const SizedBox(width: 6),
                    Text(formatDateShort(ev.eventDate),
                        style: AppTheme.mono(size: 12, color: AppColors.amber)),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    const Icon(Icons.location_on_outlined, size: 16, color: AppColors.silver),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(ev.location,
                          style: AppTheme.body(size: 12.5, color: AppColors.silver)),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                NeonButton(
                  label: ev.isGoing ? 'Spot Reserved (Tap to Cancel)' : 'Count Me In • RSVP',
                  icon: ev.isGoing ? Icons.check_circle_rounded : Icons.local_fire_department_rounded,
                  color: ev.isGoing ? AppColors.emerald : AppColors.crimson,
                  outlined: ev.isGoing,
                  height: 46,
                  loading: _togglingId == ev.id,
                  onPressed: () => _toggleRsvp(ev),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
