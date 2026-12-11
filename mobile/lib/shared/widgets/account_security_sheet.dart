import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/network/api_client.dart';
import '../../core/providers/auth_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../features/auth/client_onboarding_screen.dart';
import '../../features/auth/owner_security_setup_screen.dart';
import 'neon_button.dart';

/// Shared App Store & Google Play compliant Account Security sheet
/// for both Owners and Clients: Change Password, Legal Policies, and Account Deactivation.
Future<void> showAccountSecuritySheet(BuildContext context, WidgetRef ref) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => _AccountSecurityModal(parentContext: context),
  );
}

class _AccountSecurityModal extends ConsumerWidget {
  final BuildContext parentContext;

  const _AccountSecurityModal({required this.parentContext});

  Future<void> _openPolicy(WidgetRef ref, String path) async {
    final base = ref.read(apiClientProvider).baseUrl;
    final uri = Uri.tryParse('$base$path');
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _openChangePassword(BuildContext context, WidgetRef ref) async {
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
              width: 130,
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
                    if (parentContext.mounted) {
                      ScaffoldMessenger.of(parentContext).showSnackBar(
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

  Future<void> _openDeleteAccount(BuildContext context, WidgetRef ref) async {
    final passCtrl = TextEditingController();
    bool deleting = false;
    String? err;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => AlertDialog(
          title: Text(
            'DEACTIVATE ACCOUNT',
            style: AppTheme.display(size: 14.5, color: AppColors.crimson),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'This will permanently deactivate your login and remove your stored face portrait. Enter your current password to confirm.',
                style: AppTheme.body(size: 12.5, color: AppColors.silver),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: passCtrl,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Confirm Password'),
              ),
              if (err != null) ...[
                const SizedBox(height: 10),
                Text(err!, style: AppTheme.body(size: 12, color: AppColors.crimson)),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: deleting ? null : () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            SizedBox(
              width: 140,
              child: NeonButton(
                label: 'Deactivate',
                height: 42,
                color: AppColors.crimson,
                loading: deleting,
                onPressed: () async {
                  setModal(() {
                    deleting = true;
                    err = null;
                  });
                  try {
                    await ref.read(authProvider.notifier).deleteAccount(passCtrl.text);
                    if (ctx.mounted) Navigator.of(ctx).pop();
                  } catch (e) {
                    setModal(() {
                      deleting = false;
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
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).user;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('SECURITY & PRIVACY', style: AppTheme.display(size: 15.5)),
            const SizedBox(height: 4),
            Text(
              'Signed in as ${user?.fullName ?? ''} (@${user?.username ?? ''})',
              style: AppTheme.mono(size: 11.5, color: AppColors.cyan),
            ),
            const SizedBox(height: 16),
            _tile(
              icon: Icons.lock_reset_rounded,
              color: AppColors.cyan,
              title: (user?.isOwner ?? false)
                  ? 'Verify Phone & Update Owner Credentials'
                  : 'Change Password',
              subtitle: (user?.isOwner ?? false)
                  ? 'Phone OTP verification required to update username, password & bank details'
                  : 'Update your Argon2id-encrypted login password',
              onTap: () {
                Navigator.of(context).pop();
                if (user?.isOwner ?? false) {
                  Navigator.of(parentContext).push(
                    MaterialPageRoute(
                      builder: (_) => const OwnerSecuritySetupScreen(isInitialSetup: false),
                    ),
                  );
                } else {
                  _openChangePassword(parentContext, ref);
                }
              },
            ),
            if (user?.isClient ?? false) ...[
              const SizedBox(height: 8),
              _tile(
                icon: Icons.person_outline_rounded,
                color: AppColors.emerald,
                title: 'Edit My Profile & Bank Details',
                subtitle: 'Update mobile number, email, emergency contact & optional bank info',
                onTap: () {
                  Navigator.of(context).pop();
                  Navigator.of(parentContext).push(
                    MaterialPageRoute(
                      builder: (_) => const ClientOnboardingScreen(isInitialSetup: false),
                    ),
                  );
                },
              ),
            ],
            const SizedBox(height: 8),
            _tile(
              icon: Icons.privacy_tip_outlined,
              color: AppColors.silver,
              title: 'Privacy Policy',
              subtitle: 'How Body Labs protects member data & face photos',
              onTap: () => _openPolicy(ref, '/privacy'),
            ),
            const SizedBox(height: 8),
            _tile(
              icon: Icons.description_outlined,
              color: AppColors.silver,
              title: 'Terms & Refund Policy',
              subtitle: 'Membership & PayHere online payment policies',
              onTap: () => _openPolicy(ref, '/terms'),
            ),
            const SizedBox(height: 8),
            _tile(
              icon: Icons.person_off_outlined,
              color: AppColors.crimson,
              title: 'Deactivate / Delete Account',
              subtitle: 'Deactivate login & erase stored face portrait',
              onTap: () {
                Navigator.of(context).pop();
                _openDeleteAccount(parentContext, ref);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _tile({
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: AppColors.obsidianCard,
          border: Border.all(color: AppColors.glassBorder),
        ),
        child: Row(
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppTheme.body(size: 14, weight: FontWeight.w700)),
                  Text(subtitle, style: AppTheme.body(size: 11.5, color: AppColors.silver)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: AppColors.slate),
          ],
        ),
      ),
    );
  }
}
