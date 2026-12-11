import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../../core/models/models.dart';
import '../../core/network/api_client.dart';
import '../../core/providers/auth_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../shared/widgets/glass_card.dart';
import '../../shared/widgets/neon_button.dart';
import 'owner_shell.dart';

class OwnerEventsTab extends ConsumerStatefulWidget {
  const OwnerEventsTab({super.key});

  @override
  ConsumerState<OwnerEventsTab> createState() => _OwnerEventsTabState();
}

class _OwnerEventsTabState extends ConsumerState<OwnerEventsTab> {
  List<GymEventModel> _events = [];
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
      final branchId = ref.read(authProvider).selectedBranchId;
      final res = await api.dio.get(
        '/api/events',
        queryParameters: {if (branchId != null) 'branchId': branchId},
      );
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

  Future<void> _createEventModal() async {
    final branches = ref.read(authProvider).ownedBranches;
    String? branchId = ref.read(authProvider).selectedBranchId;
    String category = 'SPECIAL_EVENT';
    DateTime pickedDate = DateTime.now().add(const Duration(days: 7));
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final locationCtrl = TextEditingController();
    final capCtrl = TextEditingController(text: '80');
    XFile? pickedBanner;
    Uint8List? bannerBytes;
    bool saving = false;

    final ok = await showModalBottomSheet<bool>(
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
                Text('PUBLISH SPECIAL EVENT', style: AppTheme.display(size: 16)),
                const SizedBox(height: 14),
                if (bannerBytes != null) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Image.memory(bannerBytes!, height: 120, fit: BoxFit.cover),
                  ),
                  const SizedBox(height: 8),
                ],
                OutlinedButton.icon(
                  onPressed: () async {
                    final img = await ImagePicker().pickImage(
                      source: ImageSource.gallery,
                      maxWidth: 1400,
                      imageQuality: 85,
                    );
                    if (img != null) {
                      final b = await img.readAsBytes();
                      setModal(() {
                        pickedBanner = img;
                        bannerBytes = b;
                      });
                    }
                  },
                  icon: const Icon(Icons.image_outlined, size: 17),
                  label: Text(
                    bannerBytes == null ? 'Upload Event Banner (Optional)' : 'Change Event Banner',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(labelText: 'Event Title'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: category,
                  dropdownColor: AppColors.obsidianElevated,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: const [
                    DropdownMenuItem(value: 'SPECIAL_EVENT', child: Text('Special Event')),
                    DropdownMenuItem(value: 'COMPETITION', child: Text('Competition')),
                    DropdownMenuItem(value: 'CHALLENGE', child: Text('Transformation Challenge')),
                    DropdownMenuItem(value: 'WORKSHOP', child: Text('Workshop / Seminar')),
                  ],
                  onChanged: (v) => setModal(() => category = v ?? category),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String?>(
                  initialValue: branchId,
                  dropdownColor: AppColors.obsidianElevated,
                  decoration: const InputDecoration(labelText: 'Target Audience'),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('All Branches (Network-Wide)'),
                    ),
                    ...branches.map(
                      (b) => DropdownMenuItem<String?>(value: b.id, child: Text(b.name)),
                    ),
                  ],
                  onChanged: (v) => setModal(() => branchId = v),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () async {
                    final d = await showDatePicker(
                      context: ctx,
                      firstDate: DateTime.now(),
                      lastDate: DateTime.now().add(const Duration(days: 365)),
                      initialDate: pickedDate,
                    );
                    if (d != null) setModal(() => pickedDate = d);
                  },
                  icon: const Icon(Icons.event_rounded),
                  label: Text('Event Date: ${formatDateShort(pickedDate)}'),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: locationCtrl,
                        decoration: const InputDecoration(labelText: 'Location / Floor'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: capCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Capacity'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: descCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Event Details'),
                ),
                const SizedBox(height: 18),
                NeonButton(
                  label: 'Broadcast to Athletes',
                  icon: Icons.campaign_rounded,
                  loading: saving,
                  onPressed: () async {
                    setModal(() => saving = true);
                    try {
                      final map = <String, dynamic>{
                        if (branchId != null) 'branchId': branchId,
                        'title': titleCtrl.text.trim(),
                        'description': descCtrl.text.trim(),
                        'category': category,
                        'eventDate': pickedDate.toIso8601String(),
                        'location': locationCtrl.text.trim(),
                        if (capCtrl.text.trim().isNotEmpty)
                          'maxCapacity': int.tryParse(capCtrl.text.trim()),
                      };
                      if (bannerBytes != null && pickedBanner != null) {
                        final fname = pickedBanner!.name.isNotEmpty ? pickedBanner!.name : 'banner.jpg';
                        final lower = fname.toLowerCase();
                        final subtype = lower.endsWith('.png')
                            ? 'png'
                            : lower.endsWith('.webp')
                                ? 'webp'
                                : 'jpeg';
                        map['banner'] = MultipartFile.fromBytes(
                          bannerBytes!,
                          filename: fname,
                          contentType: DioMediaType('image', subtype),
                        );
                      }
                      await ref.read(apiClientProvider).dio.post(
                            '/api/events',
                            data: FormData.fromMap(map),
                          );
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
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (ok == true) _load();
  }

  Future<void> _deleteEvent(String id) async {
    try {
      await ref.read(apiClientProvider).dio.delete('/api/events/$id');
      _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(ApiClient.extractError(e))),
        );
      }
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
          child: Row(
            children: [
              Expanded(
                child: Text('SPECIAL GYM EVENTS', style: AppTheme.display(size: 14)),
              ),
              ElevatedButton.icon(
                onPressed: _createEventModal,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.crimson,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text('PUBLISH', style: AppTheme.display(size: 11)),
              ),
            ],
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator(color: AppColors.crimson))
              : _error != null
                  ? Center(child: Text(_error!, style: AppTheme.body(color: AppColors.crimson)))
                  : _events.isEmpty
                      ? Center(
                          child: Text('No special events yet. Tap PUBLISH to announce one.',
                              style: AppTheme.body(color: AppColors.silver)),
                        )
                      : RefreshIndicator(
                          color: AppColors.crimson,
                          onRefresh: _load,
                          child: ListView.builder(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
                            itemCount: _events.length,
                            itemBuilder: (ctx, i) {
                              final ev = _events[i];
                              return GlassCard(
                                margin: const EdgeInsets.only(bottom: 12),
                                padding: const EdgeInsets.all(16),
                                glowColor: AppColors.crimson,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (ev.bannerUrl != null) ...[
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(14),
                                        child: Image.network(
                                          ref.read(apiClientProvider).resolveMediaUrl(ev.bannerUrl),
                                          height: 140,
                                          width: double.infinity,
                                          fit: BoxFit.cover,
                                          headers: {
                                            if (ref.read(apiClientProvider).cachedAccessToken !=
                                                null)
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
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 9, vertical: 4),
                                          decoration: BoxDecoration(
                                            borderRadius: BorderRadius.circular(8),
                                            color: AppColors.crimson.withValues(alpha: 0.16),
                                            border: Border.all(
                                                color: AppColors.crimson.withValues(alpha: 0.6)),
                                          ),
                                          child: Text(
                                            ev.category.replaceAll('_', ' '),
                                            style:
                                                AppTheme.mono(size: 10, color: AppColors.crimson),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          ev.isNetworkWide
                                              ? 'ALL BRANCHES'
                                              : (ev.branchName ?? '').toUpperCase(),
                                          style: AppTheme.mono(size: 10, color: AppColors.cyan),
                                        ),
                                        const Spacer(),
                                        IconButton(
                                          onPressed: () => _deleteEvent(ev.id),
                                          icon: const Icon(Icons.delete_outline,
                                              size: 19, color: AppColors.silver),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text(ev.title,
                                        style: AppTheme.display(size: 15, letterSpacing: 0.8)),
                                    const SizedBox(height: 6),
                                    Text(ev.description,
                                        style: AppTheme.body(size: 13, color: AppColors.silver)),
                                    const SizedBox(height: 12),
                                    Row(
                                      children: [
                                        const Icon(Icons.calendar_month_rounded,
                                            size: 15, color: AppColors.amber),
                                        const SizedBox(width: 6),
                                        Text(formatDateShort(ev.eventDate),
                                            style:
                                                AppTheme.mono(size: 11.5, color: AppColors.amber)),
                                        const Spacer(),
                                        const Icon(Icons.people_alt_rounded,
                                            size: 15, color: AppColors.emerald),
                                        const SizedBox(width: 5),
                                        Text(
                                          '${ev.rsvpCount}${ev.maxCapacity != null ? ' / ${ev.maxCapacity}' : ''} GOING',
                                          style:
                                              AppTheme.mono(size: 11.5, color: AppColors.emerald),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(ev.location,
                                        style: AppTheme.body(size: 12, color: AppColors.slate)),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
        ),
      ],
    );
  }
}
