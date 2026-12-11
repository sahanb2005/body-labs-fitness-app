import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../../core/models/models.dart';
import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../shared/widgets/authorized_face_avatar.dart';
import '../../shared/widgets/futuristic_background.dart';
import '../../shared/widgets/glass_card.dart';
import '../../shared/widgets/neon_button.dart';
import 'owner_shell.dart';

class ClientDetailScreen extends ConsumerStatefulWidget {
  final String clientId;
  final String? heroTag;

  const ClientDetailScreen({super.key, required this.clientId, this.heroTag});

  @override
  ConsumerState<ClientDetailScreen> createState() => _ClientDetailScreenState();
}

class _ClientDetailScreenState extends ConsumerState<ClientDetailScreen> {
  ClientDetail? _client;
  int _selectedYear = DateTime.now().year;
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
      final res = await api.dio.get(
        '/api/clients/${widget.clientId}',
        queryParameters: {'year': _selectedYear},
      );
      if (mounted) {
        setState(() {
          _client = ClientDetail.fromJson(res.data['client'] as Map<String, dynamic>);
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

  Future<void> _openMarkPaymentModal({int? presetYear, int? presetMonth}) async {
    final c = _client!;
    final now = DateTime.now();
    int year = presetYear ?? now.year;
    int month = presetMonth ?? now.month;
    String method = 'CASH';
    final amountCtrl = TextEditingController(text: '${c.monthlyFeeLkr}');
    final notesCtrl = TextEditingController();
    bool saving = false;

    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            20,
            20,
            MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('MARK MONTHLY PAYMENT', style: AppTheme.display(size: 16)),
                const SizedBox(height: 6),
                Text(
                  '${c.fullName} • ${c.cardNumber}',
                  style: AppTheme.mono(size: 12, color: AppColors.cyan),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        initialValue: month,
                        dropdownColor: AppColors.obsidianElevated,
                        decoration: const InputDecoration(labelText: 'Month'),
                        items: List.generate(
                          12,
                          (i) => DropdownMenuItem(value: i + 1, child: Text(kMonthNames[i])),
                        ),
                        onChanged: (v) => setModal(() => month = v ?? month),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        initialValue: year,
                        dropdownColor: AppColors.obsidianElevated,
                        decoration: const InputDecoration(labelText: 'Year'),
                        items: [now.year - 1, now.year, now.year + 1]
                            .map((y) => DropdownMenuItem(value: y, child: Text('$y')))
                            .toList(),
                        onChanged: (v) => setModal(() => year = v ?? year),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: ChoiceChip(
                        label: const Center(child: Text('CASH')),
                        selected: method == 'CASH',
                        selectedColor: AppColors.crimson,
                        onSelected: (_) => setModal(() => method = 'CASH'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ChoiceChip(
                        label: const Center(child: Text('CARD (DESK)')),
                        selected: method == 'CARD',
                        selectedColor: AppColors.crimson,
                        onSelected: (_) => setModal(() => method = 'CARD'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: amountCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Amount (LKR)'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: notesCtrl,
                  decoration: const InputDecoration(labelText: 'Notes / Terminal Ref (Optional)'),
                ),
                const SizedBox(height: 18),
                NeonButton(
                  label: 'Confirm Payment',
                  icon: Icons.verified_rounded,
                  color: AppColors.emerald,
                  loading: saving,
                  onPressed: () async {
                    setModal(() => saving = true);
                    try {
                      final api = ref.read(apiClientProvider);
                      await api.dio.post('/api/payments/mark', data: {
                        'clientId': c.id,
                        'billingYear': year,
                        'billingMonth': month,
                        'method': method,
                        'amountLkr': int.tryParse(amountCtrl.text.trim()) ?? c.monthlyFeeLkr,
                        if (notesCtrl.text.trim().isNotEmpty) 'notes': notesCtrl.text.trim(),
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
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (ok == true) {
      ref.read(ownerRefreshCounterProvider.notifier).state++;
      _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Marked PAID for ${monthLabel(year, month)}')),
        );
      }
    }
  }

  Future<void> _updateFacePhoto() async {
    try {
      final picker = ImagePicker();
      final img = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 900,
        maxHeight: 900,
        imageQuality: 85,
      );
      if (img == null) return;
      final bytes = await img.readAsBytes();
      final name = img.name.isNotEmpty ? img.name : 'face.jpg';
      final lower = name.toLowerCase();
      final subtype = lower.endsWith('.png')
          ? 'png'
          : lower.endsWith('.webp')
              ? 'webp'
              : 'jpeg';
      final form = FormData.fromMap({
        'faceImage': MultipartFile.fromBytes(
          bytes,
          filename: name,
          contentType: DioMediaType('image', subtype),
        ),
      });
      await ref.read(apiClientProvider).dio.post(
            '/api/clients/${widget.clientId}/face',
            data: form,
          );
      ref.read(ownerRefreshCounterProvider.notifier).state++;
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Client face photo updated securely')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(ApiClient.extractError(e))),
        );
      }
    }
  }

  Future<void> _openEditMemberModal() async {
    final c = _client!;
    final nameCtrl = TextEditingController(text: c.fullName);
    final phoneCtrl = TextEditingController(text: c.phone);
    final feeCtrl = TextEditingController(text: '${c.monthlyFeeLkr}');
    String status = c.status;
    bool saving = false;

    final updated = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            20,
            20,
            MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('EDIT / PAUSE MEMBER', style: AppTheme.display(size: 15)),
                const SizedBox(height: 6),
                Text(
                  'Set status to PAUSED or INACTIVE if member stopped training so they no longer appear in Unpaid Radar.',
                  style: AppTheme.body(size: 12, color: AppColors.silver),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Full Name'),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: phoneCtrl,
                        keyboardType: TextInputType.phone,
                        decoration: const InputDecoration(labelText: 'Phone'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: feeCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Monthly Fee (LKR)'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: status,
                  dropdownColor: AppColors.obsidianElevated,
                  decoration: const InputDecoration(labelText: 'Membership Status'),
                  items: const [
                    DropdownMenuItem(value: 'ACTIVE', child: Text('ACTIVE (Billed Monthly)')),
                    DropdownMenuItem(value: 'PAUSED', child: Text('PAUSED (Temporarily Frozen)')),
                    DropdownMenuItem(value: 'INACTIVE', child: Text('INACTIVE (Left Gym)')),
                  ],
                  onChanged: (v) => setModal(() => status = v ?? status),
                ),
                const SizedBox(height: 18),
                NeonButton(
                  label: 'Save Member Changes',
                  icon: Icons.save_rounded,
                  loading: saving,
                  onPressed: () async {
                    setModal(() => saving = true);
                    try {
                      await ref.read(apiClientProvider).dio.patch(
                        '/api/clients/${c.id}',
                        data: {
                          'fullName': nameCtrl.text.trim(),
                          'phone': phoneCtrl.text.trim(),
                          'monthlyFeeLkr': int.tryParse(feeCtrl.text.trim()) ?? c.monthlyFeeLkr,
                          'status': status,
                        },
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

    if (updated == true) {
      ref.read(ownerRefreshCounterProvider.notifier).state++;
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Member profile updated')),
        );
      }
    }
  }

  Future<void> _resetClientPassword() async {
    try {
      final api = ref.read(apiClientProvider);
      final res = await api.dio.post('/api/clients/${widget.clientId}/reset-credentials');
      final creds = res.data['credentials'] as Map<String, dynamic>;
      if (!mounted) return;
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('CLIENT CREDENTIALS RESET', style: AppTheme.display(size: 14)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Share these new credentials with the member:',
                  style: AppTheme.body(size: 12.5, color: AppColors.silver)),
              const SizedBox(height: 12),
              SelectableText('Username: ${creds['username']}',
                  style: AppTheme.mono(size: 13, color: AppColors.cyan)),
              const SizedBox(height: 6),
              SelectableText('Temp Password: ${creds['temporaryPassword']}',
                  style: AppTheme.mono(size: 13, color: AppColors.emerald)),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () {
                Clipboard.setData(ClipboardData(
                  text:
                      'Body Labs Login\nUsername: ${creds['username']}\nPassword: ${creds['temporaryPassword']}',
                ));
                Navigator.of(ctx).pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Credentials copied to clipboard')),
                );
              },
              child: const Text('Copy & Close'),
            ),
          ],
        ),
      );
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
    return Scaffold(
      appBar: AppBar(
        title: const Text('ATHLETE RECORD'),
        actions: [
          if (_client != null) ...[
            IconButton(
              tooltip: 'Edit / Pause Member',
              onPressed: _openEditMemberModal,
              icon: const Icon(Icons.edit_note_rounded, color: AppColors.cyan),
            ),
            IconButton(
              tooltip: 'Reset Client Login Password',
              onPressed: _resetClientPassword,
              icon: const Icon(Icons.key_rounded, color: AppColors.amber),
            ),
          ],
        ],
      ),
      body: FuturisticBackground(
        child: _loading
            ? const Center(child: CircularProgressIndicator(color: AppColors.crimson))
            : _error != null || _client == null
                ? Center(child: Text(_error ?? 'Not found'))
                : _buildContent(_client!),
      ),
    );
  }

  Widget _buildContent(ClientDetail c) {
    final statusColor = c.currentMonthPaid ? AppColors.emerald : AppColors.crimson;

    return RefreshIndicator(
      color: AppColors.crimson,
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
        children: [
          // Identity + Face Card
          GlassCard(
            glowColor: statusColor,
            padding: const EdgeInsets.all(18),
            child: Column(
              children: [
                Row(
                  children: [
                    GestureDetector(
                      onTap: _updateFacePhoto,
                      child: Stack(
                        children: [
                          AuthorizedFaceAvatar(
                            imageUrl: c.faceImageUrl,
                            fullName: c.fullName,
                            size: 82,
                            ringColor: statusColor,
                            pulseRing: !c.currentMonthPaid,
                            borderRadius: 20,
                            heroTag: widget.heroTag,
                          ),
                          Positioned(
                            right: 0,
                            bottom: 0,
                            child: Container(
                              padding: const EdgeInsets.all(5),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: AppColors.crimson,
                                border: Border.all(color: AppColors.voidBlack, width: 1.5),
                              ),
                              child: const Icon(
                                Icons.camera_alt_rounded,
                                size: 13,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(8),
                              color: statusColor.withValues(alpha: 0.16),
                              border: Border.all(color: statusColor),
                            ),
                            child: Text(
                              c.currentMonthPaid ? 'CURRENT MONTH PAID' : 'CURRENT MONTH UNPAID',
                              style: AppTheme.mono(size: 9.5, color: statusColor),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(c.fullName,
                              style: AppTheme.body(size: 18, weight: FontWeight.w700)),
                          const SizedBox(height: 2),
                          Text(c.cardNumber,
                              style: AppTheme.mono(size: 14, color: AppColors.cyan)),
                          const SizedBox(height: 4),
                          Text(
                            '${c.branchName} • ${c.phone}',
                            style: AppTheme.body(size: 12, color: AppColors.silver),
                          ),
                          Text(
                            'Login: @${c.username} • Fee: ${formatLkr(c.monthlyFeeLkr)}',
                            style: AppTheme.mono(size: 11, color: AppColors.slate),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                NeonButton(
                  label: 'Mark Monthly Payment (Cash / Card)',
                  icon: Icons.payments_rounded,
                  color: c.currentMonthPaid ? AppColors.cyan : AppColors.crimson,
                  onPressed: () => _openMarkPaymentModal(),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // 12-Month Payment Matrix
          Row(
            children: [
              Text('$_selectedYear PAYMENT MATRIX', style: AppTheme.display(size: 13)),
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
            itemCount: c.yearMatrix.length,
            itemBuilder: (_, idx) {
              final item = c.yearMatrix[idx];
              return GestureDetector(
                onTap: item.paid
                    ? null
                    : () => _openMarkPaymentModal(presetYear: item.year, presetMonth: item.month),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    color: item.paid
                        ? AppColors.emerald.withValues(alpha: 0.16)
                        : AppColors.obsidianCard,
                    border: Border.all(
                      color: item.paid ? AppColors.emerald : AppColors.glassBorder,
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        kMonthShort[item.month - 1],
                        style: AppTheme.display(
                          size: 11.5,
                          color: item.paid ? AppColors.emerald : AppColors.silver,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Icon(
                        item.paid ? Icons.check_circle_rounded : Icons.add_circle_outline,
                        size: 16,
                        color: item.paid ? AppColors.emerald : AppColors.slate,
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 22),

          // Full Payment History Timeline
          Text('PAYMENT HISTORY (${c.payments.length})', style: AppTheme.display(size: 13)),
          const SizedBox(height: 10),
          if (c.payments.isEmpty)
            GlassCard(
              child: Text(
                'No monthly payments recorded yet.',
                style: AppTheme.body(color: AppColors.silver),
              ),
            )
          else
            ...c.payments.map(
              (p) => GlassCard(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        color: (p.status == 'PAID' ? AppColors.emerald : AppColors.amber)
                            .withValues(alpha: 0.14),
                      ),
                      child: Icon(
                        p.method == 'ONLINE_PAYHERE'
                            ? Icons.language_rounded
                            : p.method == 'CARD'
                                ? Icons.credit_card_rounded
                                : Icons.payments_rounded,
                        color: p.status == 'PAID' ? AppColors.emerald : AppColors.amber,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            monthLabel(p.billingYear, p.billingMonth),
                            style: AppTheme.body(size: 14, weight: FontWeight.w700),
                          ),
                          Text(
                            '${paymentMethodLabel(p.method)} • ${p.receiptNo}',
                            style: AppTheme.mono(size: 10.5, color: AppColors.silver),
                          ),
                          if (p.paidAt != null)
                            Text(
                              formatDateTimeShort(p.paidAt),
                              style: AppTheme.body(size: 11, color: AppColors.slate),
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
                            color: p.status == 'PAID' ? AppColors.emerald : AppColors.amber,
                          ),
                        ),
                        Text(
                          p.status,
                          style: AppTheme.mono(
                            size: 10,
                            color: p.status == 'PAID' ? AppColors.emerald : AppColors.amber,
                          ),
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
}
