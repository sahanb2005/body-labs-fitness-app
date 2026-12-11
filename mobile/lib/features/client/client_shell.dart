import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/network/api_client.dart';
import '../../core/providers/auth_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/futuristic_background.dart';
import '../../shared/widgets/neon_button.dart';
import 'client_coaches_tab.dart';
import 'client_events_tab.dart';
import 'client_home_tab.dart';
import 'client_payments_tab.dart';

final clientRefreshCounterProvider = StateProvider<int>((ref) => 0);

class ClientShell extends ConsumerStatefulWidget {
  const ClientShell({super.key});

  @override
  ConsumerState<ClientShell> createState() => _ClientShellState();
}

class _ClientShellState extends ConsumerState<ClientShell> {
  int _tabIndex = 0;

  Future<void> _openChangePasswordDialog() async {
    final currentCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    bool saving = false;
    String? err;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => AlertDialog(
          title: Text('UPDATE PASSWORD', style: AppTheme.display(size: 15)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: currentCtrl,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Current Password'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: newCtrl,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'New Password (min 8 chars)'),
              ),
              if (err != null) ...[
                const SizedBox(height: 10),
                Text(err!, style: AppTheme.body(size: 12, color: AppColors.crimson)),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            SizedBox(
              width: 140,
              child: NeonButton(
                label: 'Save',
                height: 42,
                loading: saving,
                onPressed: () async {
                  setModal(() {
                    saving = true;
                    err = null;
                  });
                  try {
                    await ref
                        .read(authProvider.notifier)
                        .changePassword(currentCtrl.text, newCtrl.text);
                    if (ctx.mounted) Navigator.of(ctx).pop();
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Password updated securely!')),
                      );
                    }
                  } catch (e) {
                    setModal(() {
                      saving = false;
                      err = ApiClient.extractError(e);
                    });
                  }
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    final user = auth.user;

    final pages = [
      ClientHomeTab(
        onGoToPayments: () => setState(() => _tabIndex = 1),
        onGoToCoaches: () => setState(() => _tabIndex = 2),
        onGoToEvents: () => setState(() => _tabIndex = 3),
      ),
      const ClientPaymentsTab(),
      const ClientCoachesTab(),
      const ClientEventsTab(),
    ];

    return Scaffold(
      extendBody: true,
      body: FuturisticBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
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
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'ATHLETE HUB',
                            style: AppTheme.display(
                              size: 12,
                              color: AppColors.crimson,
                              letterSpacing: 1.8,
                            ),
                          ),
                          Text(
                            user?.fullName ?? 'Member',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.body(size: 14.5, weight: FontWeight.w700),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Change Password',
                      onPressed: _openChangePasswordDialog,
                      icon: Icon(
                        Icons.security_rounded,
                        color: (user?.mustChangePassword ?? false)
                            ? AppColors.amber
                            : AppColors.silver,
                        size: 21,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Logout',
                      onPressed: () => ref.read(authProvider.notifier).logout(),
                      icon: const Icon(Icons.logout_rounded, color: AppColors.silver, size: 21),
                    ),
                  ],
                ),
              ),
              if (user?.mustChangePassword == true)
                GestureDetector(
                  onTap: _openChangePasswordDialog,
                  child: Container(
                    margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      color: AppColors.amber.withValues(alpha: 0.16),
                      border: Border.all(color: AppColors.amber.withValues(alpha: 0.7)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.lock_reset_rounded, color: AppColors.amber, size: 18),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'You are using a temporary password. Tap to set your private password.',
                            style: AppTheme.body(size: 12, color: AppColors.white),
                          ),
                        ),
                      ],
                    ),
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
      bottomNavigationBar: SafeArea(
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
            children: [
              _navItem(0, Icons.badge_rounded, 'Pass'),
              _navItem(1, Icons.payments_rounded, 'Payments'),
              _navItem(2, Icons.sports_gymnastics_rounded, 'Coaches'),
              _navItem(3, Icons.celebration_rounded, 'Events'),
            ],
          ),
        ),
      ),
    );
  }

  Widget _navItem(int i, IconData icon, String label) {
    final selected = _tabIndex == i;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          setState(() => _tabIndex = i);
        },
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            color: selected ? AppColors.crimson.withValues(alpha: 0.18) : Colors.transparent,
            border: selected ? Border.all(color: AppColors.crimson.withValues(alpha: 0.55)) : null,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 21, color: selected ? AppColors.crimson : AppColors.silver),
              const SizedBox(height: 3),
              Text(
                label,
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
  }
}
