import 'dart:async';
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

class OwnerMembersTab extends ConsumerStatefulWidget {
  final VoidCallback onOpenRegisterClient;

  const OwnerMembersTab({super.key, required this.onOpenRegisterClient});

  @override
  ConsumerState<OwnerMembersTab> createState() => _OwnerMembersTabState();
}

class _OwnerMembersTabState extends ConsumerState<OwnerMembersTab> {
  final _searchCtrl = TextEditingController();
  Timer? _debounce;
  List<ClientSummary> _clients = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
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
      final q = _searchCtrl.text.trim();
      final res = await api.dio.get(
        '/api/clients',
        queryParameters: {
          if (branchId != null) 'branchId': branchId,
          if (q.isNotEmpty) 'q': q,
        },
      );
      if (mounted) {
        setState(() {
          _clients = ((res.data['clients'] as List?) ?? [])
              .map((e) => ClientSummary.fromJson(e as Map<String, dynamic>))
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

  void _onQueryChanged(String _) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), _load);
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
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: _onQueryChanged,
                  decoration: InputDecoration(
                    hintText: 'Search Card No, Name or Phone...',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _searchCtrl.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear_rounded, size: 18),
                            onPressed: () {
                              _searchCtrl.clear();
                              _load();
                            },
                          )
                        : null,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                height: 54,
                child: ElevatedButton.icon(
                  onPressed: widget.onOpenRegisterClient,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.crimson,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                  icon: const Icon(Icons.person_add_rounded, size: 19),
                  label: Text('ADD', style: AppTheme.display(size: 11)),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator(color: AppColors.crimson))
              : _error != null
                  ? Center(child: Text(_error!, style: AppTheme.body(color: AppColors.crimson)))
                  : _clients.isEmpty
                      ? Center(
                          child: Text(
                            'No members found. Tap ADD to register a client.',
                            style: AppTheme.body(color: AppColors.silver),
                          ),
                        )
                      : RefreshIndicator(
                          color: AppColors.crimson,
                          onRefresh: _load,
                          child: ListView.builder(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
                            itemCount: _clients.length,
                            itemBuilder: (ctx, i) {
                              final c = _clients[i];
                              final statusColor =
                                  c.currentMonthPaid ? AppColors.emerald : AppColors.crimson;
                              return GlassCard(
                                margin: const EdgeInsets.only(bottom: 10),
                                padding: const EdgeInsets.all(13),
                                glowColor: c.currentMonthPaid ? null : AppColors.crimson,
                                onTap: () async {
                                  await Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) => ClientDetailScreen(
                                        clientId: c.id,
                                        heroTag: 'members_face_${c.id}',
                                      ),
                                    ),
                                  );
                                  _load();
                                },
                                child: Row(
                                  children: [
                                    AuthorizedFaceAvatar(
                                      imageUrl: c.faceImageUrl,
                                      fullName: c.fullName,
                                      size: 54,
                                      ringColor: statusColor,
                                      heroTag: 'members_face_${c.id}',
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  c.fullName,
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: AppTheme.body(
                                                    size: 15,
                                                    weight: FontWeight.w700,
                                                  ),
                                                ),
                                              ),
                                              Container(
                                                padding: const EdgeInsets.symmetric(
                                                    horizontal: 8, vertical: 3),
                                                decoration: BoxDecoration(
                                                  borderRadius: BorderRadius.circular(8),
                                                  color: statusColor.withValues(alpha: 0.16),
                                                  border: Border.all(color: statusColor),
                                                ),
                                                child: Text(
                                                  c.currentMonthPaid ? 'PAID' : 'UNPAID',
                                                  style: AppTheme.mono(
                                                    size: 9.5,
                                                    color: statusColor,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            '${c.cardNumber} • ${c.branchCode}',
                                            style: AppTheme.mono(size: 12, color: AppColors.cyan),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            '${c.phone} • ${formatLkr(c.monthlyFeeLkr)}/mo',
                                            style: AppTheme.body(size: 12, color: AppColors.silver),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ).animate().fadeIn(delay: (35 * i).ms);
                            },
                          ),
                        ),
        ),
      ],
    );
  }
}
