import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/models/models.dart';
import '../../core/network/api_client.dart';
import '../../core/providers/auth_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/account_security_sheet.dart';
import '../../shared/widgets/futuristic_background.dart';
import '../../shared/widgets/neon_button.dart';
import 'owner_coaches_tab.dart';
import 'owner_dashboard_tab.dart';
import 'owner_events_tab.dart';
import 'owner_members_tab.dart';
import 'owner_unpaid_radar_tab.dart';
import 'register_client_sheet.dart';

final ownerRefreshCounterProvider = StateProvider<int>((ref) => 0);

class OwnerShell extends ConsumerStatefulWidget {
  const OwnerShell({super.key});

  @override
  ConsumerState<OwnerShell> createState() => _OwnerShellState();
}

class _OwnerShellState extends ConsumerState<OwnerShell> {
  int _tabIndex = 0;

  void _triggerRefresh() {
    ref.read(ownerRefreshCounterProvider.notifier).state++;
  }

  Future<void> _openBranchSwitcher() async {
    final auth = ref.read(authProvider);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text('GYM BRANCHES', style: AppTheme.display(size: 16)),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      _openCreateBranchSheet();
                    },
                    icon: const Icon(Icons.add_circle_outline, color: AppColors.crimson),
                    label: Text(
                      'New Branch',
                      style: AppTheme.body(color: AppColors.crimson, weight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              _branchTile(
                ctx,
                title: 'All Body Labs Branches',
                subtitle: '${auth.ownedBranches.length} active locations',
                code: 'ALL',
                selected: auth.selectedBranchId == null,
                onTap: () {
                  ref.read(authProvider.notifier).selectBranch(null);
                  _triggerRefresh();
                  Navigator.of(ctx).pop();
                },
              ),
              const SizedBox(height: 8),
              ...auth.ownedBranches.map(
                (b) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _branchTile(
                    ctx,
                    title: b.name,
                    subtitle:
                        '${b.address} • LKR ${b.defaultMonthlyFeeLkr} • Due Day ${b.monthEndDueDay}',
                    code: b.code,
                    selected: auth.selectedBranchId == b.id,
                    onTap: () {
                      ref.read(authProvider.notifier).selectBranch(b.id);
                      _triggerRefresh();
                      Navigator.of(ctx).pop();
                    },
                    onEdit: () {
                      Navigator.of(ctx).pop();
                      _openBranchFormSheet(existing: b);
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _branchTile(
    BuildContext ctx, {
    required String title,
    required String subtitle,
    required String code,
    required bool selected,
    required VoidCallback onTap,
    VoidCallback? onEdit,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: selected
              ? AppColors.crimson.withValues(alpha: 0.14)
              : AppColors.obsidianCard,
          border: Border.all(
            color: selected ? AppColors.crimson : AppColors.glassBorder,
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                color: AppColors.voidBlack,
                border: Border.all(color: AppColors.glassBorder),
              ),
              child: Text(code, style: AppTheme.mono(size: 12, color: AppColors.crimson)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppTheme.body(size: 14, weight: FontWeight.w700)),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.body(size: 12, color: AppColors.silver),
                  ),
                ],
              ),
            ),
            if (onEdit != null)
              IconButton(
                tooltip: 'Edit Branch Settings',
                onPressed: onEdit,
                icon: const Icon(Icons.edit_outlined, size: 18, color: AppColors.cyan),
              ),
            if (selected) const Icon(Icons.check_circle, color: AppColors.crimson),
          ],
        ),
      ),
    );
  }

  Future<void> _openCreateBranchSheet() => _openBranchFormSheet();

  Future<void> _openBranchFormSheet({BranchModel? existing}) async {
    final isEdit = existing != null;
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final codeCtrl = TextEditingController(text: existing?.code ?? '');
    final addressCtrl = TextEditingController(text: existing?.address ?? '');
    final phoneCtrl = TextEditingController(text: existing?.phone ?? '');
    final feeCtrl = TextEditingController(text: '${existing?.defaultMonthlyFeeLkr ?? 7000}');
    final dueCtrl = TextEditingController(text: '${existing?.monthEndDueDay ?? 28}');
    bool saving = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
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
                Text(
                  isEdit ? 'EDIT BRANCH SETTINGS' : 'REGISTER GYM BRANCH',
                  style: AppTheme.display(size: 16),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Branch Name'),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: codeCtrl,
                        textCapitalization: TextCapitalization.characters,
                        decoration: const InputDecoration(labelText: 'Code (e.g. GAL)'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: feeCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Default Fee (LKR)'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: addressCtrl,
                  decoration: const InputDecoration(labelText: 'Address'),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: phoneCtrl,
                        keyboardType: TextInputType.phone,
                        decoration: const InputDecoration(labelText: 'Branch Phone'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: dueCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Due Day (1-31)'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                NeonButton(
                  label: isEdit ? 'Save Branch Changes' : 'Create Branch',
                  icon: isEdit ? Icons.save_rounded : Icons.add_business_rounded,
                  loading: saving,
                  onPressed: () async {
                    setModalState(() => saving = true);
                    try {
                      final api = ref.read(apiClientProvider);
                      final payload = {
                        'name': nameCtrl.text.trim(),
                        'code': codeCtrl.text.trim().toUpperCase(),
                        'address': addressCtrl.text.trim(),
                        'phone': phoneCtrl.text.trim(),
                        'defaultMonthlyFeeLkr': int.tryParse(feeCtrl.text.trim()) ?? 6500,
                        'monthEndDueDay': int.tryParse(dueCtrl.text.trim()) ?? 28,
                      };
                      if (isEdit) {
                        await api.dio.patch('/api/branches/${existing.id}', data: payload);
                      } else {
                        await api.dio.post('/api/branches', data: payload);
                      }
                      await ref.read(authProvider.notifier).refreshMe();
                      _triggerRefresh();
                      if (ctx.mounted) Navigator.of(ctx).pop();
                    } catch (e) {
                      setModalState(() => saving = false);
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

  Future<void> _openRegisterClient() async {
    final created = await showRegisterClientSheet(context, ref);
    if (created) {
      _triggerRefresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    BranchModel? activeBranch;
    if (auth.selectedBranchId != null) {
      for (final b in auth.ownedBranches) {
        if (b.id == auth.selectedBranchId) activeBranch = b;
      }
    }

    final pages = [
      OwnerDashboardTab(
        onOpenUnpaidTab: () => setState(() => _tabIndex = 2),
        onOpenRegisterClient: _openRegisterClient,
        onOpenBranches: _openBranchSwitcher,
      ),
      OwnerMembersTab(onOpenRegisterClient: _openRegisterClient),
      const OwnerUnpaidRadarTab(),
      const OwnerCoachesTab(),
      const OwnerEventsTab(),
    ];

    return Scaffold(
      extendBody: true,
      body: FuturisticBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              // Command Top Bar
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 14, 8),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.crimson, width: 1.5),
                      ),
                      child: ClipOval(
                        child: Image.asset(
                          'assets/images/body_labs_logo.png',
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: GestureDetector(
                        onTap: _openBranchSwitcher,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            color: AppColors.obsidianCard.withValues(alpha: 0.9),
                            border: Border.all(color: AppColors.glassBorder),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.location_city_rounded,
                                  size: 16, color: AppColors.crimson),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  activeBranch != null
                                      ? '${activeBranch.name} (${activeBranch.code})'
                                      : 'ALL BRANCHES (${auth.ownedBranches.length})',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTheme.body(size: 12.5, weight: FontWeight.w700),
                                ),
                              ),
                              const Icon(Icons.keyboard_arrow_down_rounded,
                                  size: 18, color: AppColors.silver),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      tooltip: 'Register New Client',
                      onPressed: _openRegisterClient,
                      style: IconButton.styleFrom(
                        backgroundColor: AppColors.crimson.withValues(alpha: 0.18),
                        side: BorderSide(color: AppColors.crimson.withValues(alpha: 0.6)),
                      ),
                      icon: const Icon(Icons.person_add_alt_1_rounded,
                          color: AppColors.crimson, size: 20),
                    ),
                    IconButton(
                      tooltip: 'Security & Privacy',
                      onPressed: () => showAccountSecuritySheet(context, ref),
                      icon: const Icon(Icons.security_rounded, color: AppColors.silver, size: 20),
                    ),
                    IconButton(
                      tooltip: 'Logout',
                      onPressed: () => ref.read(authProvider.notifier).logout(),
                      icon: const Icon(Icons.logout_rounded, color: AppColors.silver, size: 20),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: IndexedStack(
                  index: _tabIndex,
                  children: pages,
                ),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: _FuturisticOwnerNavBar(
        currentIndex: _tabIndex,
        onTap: (i) {
          HapticFeedback.selectionClick();
          setState(() => _tabIndex = i);
        },
      ),
    );
  }
}

class _FuturisticOwnerNavBar extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;

  const _FuturisticOwnerNavBar({
    required this.currentIndex,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final items = const [
      (Icons.dashboard_rounded, 'Hub'),
      (Icons.people_alt_rounded, 'Members'),
      (Icons.radar_rounded, 'Unpaid'),
      (Icons.sports_gymnastics_rounded, 'Coaches'),
      (Icons.celebration_rounded, 'Events'),
    ];

    return SafeArea(
      child: Container(
        margin: const EdgeInsets.fromLTRB(14, 0, 14, 12),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          color: AppColors.carbonSurface.withValues(alpha: 0.94),
          border: Border.all(color: AppColors.glassBorder, width: 1.2),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.65),
              blurRadius: 24,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: List.generate(items.length, (i) {
            final selected = currentIndex == i;
            final isRadar = i == 2;
            final activeColor = isRadar ? AppColors.crimson : AppColors.crimson;
            return Expanded(
              child: GestureDetector(
                onTap: () => onTap(i),
                behavior: HitTestBehavior.opaque,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    color: selected
                        ? activeColor.withValues(alpha: 0.18)
                        : Colors.transparent,
                    border: selected
                        ? Border.all(color: activeColor.withValues(alpha: 0.55))
                        : null,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        items[i].$1,
                        size: 21,
                        color: selected ? activeColor : AppColors.silver,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        items[i].$2,
                        style: AppTheme.body(
                          size: 10.5,
                          weight: selected ? FontWeight.w700 : FontWeight.w500,
                          color: selected ? AppColors.white : AppColors.silver,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
        ),
      ),
    );
  }
}
