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
import '../../shared/widgets/authorized_face_avatar.dart';
import '../../shared/widgets/glass_card.dart';
import '../../shared/widgets/neon_button.dart';
import 'owner_shell.dart';

class OwnerCoachesTab extends ConsumerStatefulWidget {
  const OwnerCoachesTab({super.key});

  @override
  ConsumerState<OwnerCoachesTab> createState() => _OwnerCoachesTabState();
}

class _OwnerCoachesTabState extends ConsumerState<OwnerCoachesTab> {
  int _segment = 0; // 0 = Coaches & Packages, 1 = Client Bookings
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
      final branchId = ref.read(authProvider).selectedBranchId;
      final q = {if (branchId != null) 'branchId': branchId};
      final results = await Future.wait([
        api.dio.get('/api/coaches', queryParameters: q),
        api.dio.get('/api/coaches/bookings', queryParameters: q),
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

  Future<void> _addCoachModal() async {
    final branches = ref.read(authProvider).ownedBranches;
    if (branches.isEmpty) return;
    String branchId = ref.read(authProvider).selectedBranchId ?? branches.first.id;
    final nameCtrl = TextEditingController();
    final specCtrl = TextEditingController();
    final bioCtrl = TextEditingController();
    final expCtrl = TextEditingController(text: '4');
    XFile? pickedPhoto;
    Uint8List? photoBytes;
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
                Text('ADD GYM COACH', style: AppTheme.display(size: 16)),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        color: AppColors.obsidianElevated,
                        border: Border.all(
                          color: photoBytes != null ? AppColors.emerald : AppColors.glassBorder,
                        ),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(15),
                        child: photoBytes != null
                            ? Image.memory(photoBytes!, fit: BoxFit.cover)
                            : const Icon(Icons.person_outline_rounded, color: AppColors.silver),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final img = await ImagePicker().pickImage(
                            source: ImageSource.gallery,
                            maxWidth: 900,
                            imageQuality: 85,
                          );
                          if (img != null) {
                            final b = await img.readAsBytes();
                            setModal(() {
                              pickedPhoto = img;
                              photoBytes = b;
                            });
                          }
                        },
                        icon: const Icon(Icons.photo_camera_rounded, size: 17),
                        label: const Text('Upload Coach Photo (Optional)'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: branchId,
                  dropdownColor: AppColors.obsidianElevated,
                  decoration: const InputDecoration(labelText: 'Branch'),
                  items: branches
                      .map((b) => DropdownMenuItem(value: b.id, child: Text(b.name)))
                      .toList(),
                  onChanged: (v) => setModal(() => branchId = v ?? branchId),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Coach Name'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: specCtrl,
                  decoration: const InputDecoration(labelText: 'Specialty (e.g. Hypertrophy)'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: expCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Experience (Years)'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: bioCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Bio'),
                ),
                const SizedBox(height: 18),
                NeonButton(
                  label: 'Save Coach',
                  icon: Icons.person_add_rounded,
                  loading: saving,
                  onPressed: () async {
                    setModal(() => saving = true);
                    try {
                      final map = <String, dynamic>{
                        'branchId': branchId,
                        'name': nameCtrl.text.trim(),
                        'specialty': specCtrl.text.trim(),
                        'bio': bioCtrl.text.trim(),
                        'experienceYears': int.tryParse(expCtrl.text.trim()) ?? 3,
                      };
                      if (photoBytes != null && pickedPhoto != null) {
                        final fname = pickedPhoto!.name.isNotEmpty ? pickedPhoto!.name : 'coach.jpg';
                        final lower = fname.toLowerCase();
                        final subtype = lower.endsWith('.png')
                            ? 'png'
                            : lower.endsWith('.webp')
                                ? 'webp'
                                : 'jpeg';
                        map['photo'] = MultipartFile.fromBytes(
                          photoBytes!,
                          filename: fname,
                          contentType: DioMediaType('image', subtype),
                        );
                      }
                      await ref.read(apiClientProvider).dio.post(
                            '/api/coaches',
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

  Future<void> _addPackageModal(CoachModel coach) async {
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final sessionsCtrl = TextEditingController(text: '1');
    final priceCtrl = TextEditingController(text: '4500');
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
                Text('NEW PACKAGE • ${coach.name.toUpperCase()}',
                    style: AppTheme.display(size: 14)),
                const SizedBox(height: 14),
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(labelText: 'Package Title'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: descCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'What is included'),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: sessionsCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Sessions'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: priceCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Price (LKR)'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                NeonButton(
                  label: 'Publish Coach Package',
                  icon: Icons.add_card_rounded,
                  loading: saving,
                  onPressed: () async {
                    setModal(() => saving = true);
                    try {
                      await ref
                          .read(apiClientProvider)
                          .dio
                          .post('/api/coaches/${coach.id}/packages', data: {
                        'title': titleCtrl.text.trim(),
                        'description': descCtrl.text.trim(),
                        'sessionsCount': int.tryParse(sessionsCtrl.text.trim()) ?? 1,
                        'durationMinutes': 60,
                        'priceLkr': int.tryParse(priceCtrl.text.trim()) ?? 4500,
                      });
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

  Future<void> _addSlotModal(CoachModel coach) async {
    DateTime pickedDate = DateTime.now().add(const Duration(days: 1));
    final startCtrl = TextEditingController(text: '07:00');
    final endCtrl = TextEditingController(text: '08:00');
    bool saving = false;

    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('OPEN COACH SLOT', style: AppTheme.display(size: 15)),
              const SizedBox(height: 6),
              Text(coach.name, style: AppTheme.body(color: AppColors.silver)),
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: () async {
                  final d = await showDatePicker(
                    context: ctx,
                    firstDate: DateTime.now(),
                    lastDate: DateTime.now().add(const Duration(days: 90)),
                    initialDate: pickedDate,
                  );
                  if (d != null) setModal(() => pickedDate = d);
                },
                icon: const Icon(Icons.calendar_today_rounded),
                label: Text('Date: ${pickedDate.toIso8601String().substring(0, 10)}'),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: startCtrl,
                      decoration: const InputDecoration(labelText: 'Start (HH:mm)'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: endCtrl,
                      decoration: const InputDecoration(labelText: 'End (HH:mm)'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              NeonButton(
                label: 'Publish Available Date',
                icon: Icons.event_available_rounded,
                color: AppColors.cyan,
                loading: saving,
                onPressed: () async {
                  setModal(() => saving = true);
                  try {
                    final dateIso = pickedDate.toIso8601String().substring(0, 10);
                    await ref
                        .read(apiClientProvider)
                        .dio
                        .post('/api/coaches/${coach.id}/slots', data: {
                      'slots': [
                        {
                          'slotDate': dateIso,
                          'startTime': startCtrl.text.trim(),
                          'endTime': endCtrl.text.trim(),
                        }
                      ],
                    });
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
    );
    if (ok == true) _load();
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
                child: _segBtn('Coaches (${_coaches.length})', 0),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _segBtn('Bookings (${_bookings.length})', 1),
              ),
              const SizedBox(width: 8),
              IconButton(
                onPressed: _addCoachModal,
                style: IconButton.styleFrom(
                  backgroundColor: AppColors.crimson,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                icon: const Icon(Icons.add, color: Colors.white),
              ),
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
                      child: _segment == 0 ? _buildCoachesList() : _buildBookingsList(),
                    ),
        ),
      ],
    );
  }

  Widget _segBtn(String text, int index) {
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
            text,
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

  Widget _buildCoachesList() {
    if (_coaches.isEmpty) {
      return Center(
        child: Text('No coaches yet. Tap + to add a coach.',
            style: AppTheme.body(color: AppColors.silver)),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
      itemCount: _coaches.length,
      itemBuilder: (ctx, i) {
        final coach = _coaches[i];
        return GlassCard(
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  AuthorizedFaceAvatar(
                    imageUrl: coach.photoUrl,
                    fullName: coach.name,
                    size: 48,
                    ringColor: AppColors.crimson,
                    borderRadius: 14,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(coach.name, style: AppTheme.body(size: 15.5, weight: FontWeight.w700)),
                        Text(coach.specialty,
                            style: AppTheme.body(size: 12, color: AppColors.cyan)),
                        Text('${coach.experienceYears} yrs • ${coach.branchName}',
                            style: AppTheme.body(size: 11.5, color: AppColors.silver)),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Remove Coach',
                    onPressed: () async {
                      try {
                        await ref.read(apiClientProvider).dio.delete('/api/coaches/${coach.id}');
                        _load();
                      } catch (e) {
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(ApiClient.extractError(e))),
                          );
                        }
                      }
                    },
                    icon: const Icon(Icons.delete_outline, size: 19, color: AppColors.silver),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(coach.bio, style: AppTheme.body(size: 12.5, color: AppColors.silver)),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _addPackageModal(coach),
                      icon: const Icon(Icons.add_box_outlined, size: 16),
                      label: const Text('Add Package'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _addSlotModal(coach),
                      icon: const Icon(Icons.calendar_month_rounded, size: 16),
                      label: const Text('Add Date Slot'),
                    ),
                  ),
                ],
              ),
              if (coach.packages.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text('PACKAGES', style: AppTheme.mono(size: 10.5, color: AppColors.silver)),
                const SizedBox(height: 6),
                ...coach.packages.map(
                  (p) => Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      color: AppColors.voidBlack.withValues(alpha: 0.6),
                      border: Border.all(color: AppColors.glassBorder),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(p.title,
                                  style: AppTheme.body(size: 13, weight: FontWeight.w700)),
                              Text('${p.sessionsCount} session(s) • ${p.durationMinutes} min',
                                  style: AppTheme.body(size: 11, color: AppColors.silver)),
                            ],
                          ),
                        ),
                        Text(formatLkr(p.priceLkr),
                            style: AppTheme.mono(size: 12.5, color: AppColors.emerald)),
                      ],
                    ),
                  ),
                ),
              ],
              if (coach.slots.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text('UPCOMING SLOTS (${coach.slots.length})',
                    style: AppTheme.mono(size: 10.5, color: AppColors.silver)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: coach.slots.take(8).map((s) {
                    final color = s.isBooked ? AppColors.amber : AppColors.cyan;
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        color: color.withValues(alpha: 0.14),
                        border: Border.all(color: color.withValues(alpha: 0.5)),
                      ),
                      child: Text(
                        '${s.slotDate} ${s.startTime}${s.isBooked ? ' (BOOKED)' : ''}',
                        style: AppTheme.mono(size: 10, color: color),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildBookingsList() {
    if (_bookings.isEmpty) {
      return Center(
        child: Text('No client coach bookings yet.',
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
          padding: const EdgeInsets.all(14),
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
              Text(
                'Athlete: ${b.clientName ?? '-'} (${b.clientCardNumber ?? ''})',
                style: AppTheme.body(size: 12.5, color: AppColors.silver),
              ),
              Text(
                'Coach: ${b.coachName} • ${b.slotDate} ${b.startTime}-${b.endTime}',
                style: AppTheme.mono(size: 11.5, color: AppColors.cyan),
              ),
              const SizedBox(height: 6),
              Text(formatLkr(b.amountLkr),
                  style: AppTheme.mono(size: 13, color: AppColors.emerald)),
            ],
          ),
        );
      },
    );
  }
}
