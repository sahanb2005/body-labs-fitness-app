import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/network/api_client.dart';
import '../../core/providers/auth_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/futuristic_background.dart';
import '../../shared/widgets/glass_card.dart';
import '../../shared/widgets/neon_button.dart';

/// First-Time Client Athlete Onboarding & Profile Update Screen
/// Lets clients update process-relevant data: phone, email (for PayHere receipts),
/// optional emergency contact / NIC, optional bank details, and private password.
class ClientOnboardingScreen extends ConsumerStatefulWidget {
  final bool isInitialSetup;

  const ClientOnboardingScreen({super.key, this.isInitialSetup = false});

  @override
  ConsumerState<ClientOnboardingScreen> createState() =>
      _ClientOnboardingScreenState();
}

class _ClientOnboardingScreenState
    extends ConsumerState<ClientOnboardingScreen> {
  final _phoneCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _nicCtrl = TextEditingController();
  final _emergencyCtrl = TextEditingController();
  final _currentPassCtrl = TextEditingController();
  final _newPassCtrl = TextEditingController();
  final _bankNameCtrl = TextEditingController();
  final _bankBranchCtrl = TextEditingController();
  final _bankHolderCtrl = TextEditingController();
  final _bankAccountCtrl = TextEditingController();

  bool _showBankSection = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final auth = ref.read(authProvider);
    final user = auth.user;
    final profile = auth.clientProfile;
    _phoneCtrl.text = profile?.phone ?? user?.phone ?? '';
    _emailCtrl.text = user?.email ?? '';
    _nicCtrl.text = profile?.nicNumber ?? '';
    _emergencyCtrl.text = profile?.emergencyContact ?? '';
    _bankNameCtrl.text = user?.bankName ?? '';
    _bankBranchCtrl.text = user?.bankBranch ?? '';
    _bankHolderCtrl.text = user?.bankAccountHolder ?? '';
    _bankAccountCtrl.text = user?.bankAccountNumber ?? '';
    _showBankSection = (user?.bankName?.isNotEmpty ?? false) ||
        (user?.bankAccountNumber?.isNotEmpty ?? false);
  }

  @override
  void dispose() {
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    _nicCtrl.dispose();
    _emergencyCtrl.dispose();
    _currentPassCtrl.dispose();
    _newPassCtrl.dispose();
    _bankNameCtrl.dispose();
    _bankBranchCtrl.dispose();
    _bankHolderCtrl.dispose();
    _bankAccountCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit({bool skipOptional = false}) async {
    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final newPass = skipOptional ? '' : _newPassCtrl.text;
      if (newPass.isNotEmpty && newPass.length < 8) {
        setState(() {
          _saving = false;
          _error = 'New password must be at least 8 characters';
        });
        return;
      }

      await ref.read(authProvider.notifier).completeClientOnboarding(
            phone: _phoneCtrl.text.trim().isNotEmpty ? _phoneCtrl.text.trim() : null,
            email: skipOptional ? null : _emailCtrl.text,
            nicNumber: skipOptional ? null : _nicCtrl.text,
            emergencyContact: skipOptional ? null : _emergencyCtrl.text,
            bankName: (!skipOptional && _showBankSection) ? _bankNameCtrl.text : null,
            bankBranch: (!skipOptional && _showBankSection) ? _bankBranchCtrl.text : null,
            bankAccountHolder: (!skipOptional && _showBankSection) ? _bankHolderCtrl.text : null,
            bankAccountNumber: (!skipOptional && _showBankSection) ? _bankAccountCtrl.text : null,
            currentPassword: newPass.isNotEmpty ? _currentPassCtrl.text : null,
            newPassword: newPass.isNotEmpty ? newPass : null,
          );

      HapticFeedback.heavyImpact();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Athlete profile saved! Welcome to Body Labs.')),
      );
      if (!widget.isInitialSetup) {
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = ApiClient.extractError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    final profile = auth.clientProfile;
    final mustChange = auth.user?.mustChangePassword ?? false;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isInitialSetup ? 'COMPLETE ATHLETE PROFILE' : 'MY PROFILE DETAILS'),
        actions: [
          if (widget.isInitialSetup)
            IconButton(
              tooltip: 'Logout',
              onPressed: () => ref.read(authProvider.notifier).logout(),
              icon: const Icon(Icons.logout_rounded, color: AppColors.silver),
            ),
        ],
      ),
      body: FuturisticBackground(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 36),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              GlassCard(
                glowColor: AppColors.crimson,
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'WELCOME, ${(auth.user?.fullName ?? 'ATHLETE').toUpperCase()}',
                      style: AppTheme.display(size: 14, color: AppColors.crimson),
                    ),
                    const SizedBox(height: 4),
                    if (profile != null)
                      Text(
                        'Card: ${profile.cardNumber} • ${profile.branch?.name ?? 'Body Labs'}',
                        style: AppTheme.mono(size: 11.5, color: AppColors.cyan),
                      ),
                    const SizedBox(height: 6),
                    Text(
                      'Confirm your contact details for gym reminders & PayHere receipts. Bank details are completely optional.',
                      style: AppTheme.body(size: 12.5, color: AppColors.silver),
                    ),
                  ],
                ),
              ).animate().fadeIn(duration: 300.ms),
              const SizedBox(height: 14),

              // Contact & Process Info
              GlassCard(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('CONTACT & RECEIPT INFO',
                        style: AppTheme.display(size: 12, color: AppColors.cyan)),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _phoneCtrl,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(
                        labelText: 'Mobile Number (WhatsApp / PayHere)',
                        prefixIcon: Icon(Icons.phone_outlined),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _emailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(
                        labelText: 'Email Address (For Digital Receipts)',
                        prefixIcon: Icon(Icons.email_outlined),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _emergencyCtrl,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(
                        labelText: 'Emergency Contact (Optional)',
                        prefixIcon: Icon(Icons.health_and_safety_outlined),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _nicCtrl,
                      decoration: const InputDecoration(
                        labelText: 'NIC Number (Optional)',
                        prefixIcon: Icon(Icons.badge_outlined),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Optional Private Password Upgrade
              GlassCard(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      mustChange
                          ? 'SET YOUR PRIVATE PASSWORD (RECOMMENDED)'
                          : 'UPDATE PASSWORD (OPTIONAL)',
                      style: AppTheme.display(size: 11.5, color: AppColors.amber),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _currentPassCtrl,
                      obscureText: true,
                      decoration: const InputDecoration(
                        labelText: 'Current / Temporary Password',
                        prefixIcon: Icon(Icons.lock_outline_rounded),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _newPassCtrl,
                      obscureText: true,
                      decoration: const InputDecoration(
                        labelText: 'New Personal Password (min 8 chars)',
                        prefixIcon: Icon(Icons.vpn_key_outlined),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Optional Bank Details (Expandable)
              GlassCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    InkWell(
                      onTap: () => setState(() => _showBankSection = !_showBankSection),
                      child: Row(
                        children: [
                          const Icon(Icons.account_balance_outlined,
                              size: 19, color: AppColors.emerald),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Bank Details (Optional — Only if needed)',
                              style: AppTheme.body(size: 13.5, weight: FontWeight.w700),
                            ),
                          ),
                          Icon(
                            _showBankSection
                                ? Icons.keyboard_arrow_up_rounded
                                : Icons.keyboard_arrow_down_rounded,
                            color: AppColors.silver,
                          ),
                        ],
                      ),
                    ),
                    if (_showBankSection) ...[
                      const SizedBox(height: 14),
                      TextField(
                        controller: _bankNameCtrl,
                        decoration: const InputDecoration(labelText: 'Bank Name (Optional)'),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _bankBranchCtrl,
                        decoration: const InputDecoration(labelText: 'Branch (Optional)'),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _bankHolderCtrl,
                        decoration: const InputDecoration(labelText: 'Account Holder Name'),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _bankAccountCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Account Number'),
                      ),
                    ],
                  ],
                ),
              ),

              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: AppTheme.body(size: 12.5, color: AppColors.crimson),
                ),
              ],
              const SizedBox(height: 18),
              NeonButton(
                label: widget.isInitialSetup ? 'Save & Enter Athlete Hub' : 'Save Profile Changes',
                icon: Icons.verified_rounded,
                color: AppColors.emerald,
                loading: _saving,
                onPressed: () => _submit(),
              ),
              if (widget.isInitialSetup) ...[
                const SizedBox(height: 10),
                TextButton(
                  onPressed: _saving ? null : () => _submit(skipOptional: true),
                  child: Text(
                    'Skip Optional Details & Continue',
                    style: AppTheme.body(size: 12.5, color: AppColors.silver),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
