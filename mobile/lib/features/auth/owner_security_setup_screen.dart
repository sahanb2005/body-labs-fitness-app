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

/// 2-Step Owner Security Verification & Profile Setup
/// Step 1: Verify Owner's Mobile Number via 6-digit OTP
/// Step 2: Update Username, Strong Password, Contact & Optional Bank Details
class OwnerSecuritySetupScreen extends ConsumerStatefulWidget {
  final bool isInitialSetup;

  const OwnerSecuritySetupScreen({super.key, this.isInitialSetup = false});

  @override
  ConsumerState<OwnerSecuritySetupScreen> createState() =>
      _OwnerSecuritySetupScreenState();
}

class _OwnerSecuritySetupScreenState
    extends ConsumerState<OwnerSecuritySetupScreen> {
  final _phoneCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();
  final _fullNameCtrl = TextEditingController();
  final _usernameCtrl = TextEditingController();
  final _newPasswordCtrl = TextEditingController();
  final _confirmPasswordCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _bankNameCtrl = TextEditingController();
  final _bankBranchCtrl = TextEditingController();
  final _bankHolderCtrl = TextEditingController();
  final _bankAccountCtrl = TextEditingController();

  bool _otpSent = false;
  bool _sendingOtp = false;
  bool _verifyingOtp = false;
  bool _savingProfile = false;
  bool _showBankFields = false;
  String? _devOtpPreview;
  String? _otpVerificationToken;
  String? _error;

  @override
  void initState() {
    super.initState();
    final user = ref.read(authProvider).user;
    if (user != null) {
      _phoneCtrl.text = user.phone ?? '';
      _fullNameCtrl.text = user.fullName;
      _usernameCtrl.text = user.username;
      _emailCtrl.text = user.email ?? '';
      _bankNameCtrl.text = user.bankName ?? '';
      _bankBranchCtrl.text = user.bankBranch ?? '';
      _bankHolderCtrl.text = user.bankAccountHolder ?? '';
      _bankAccountCtrl.text = user.bankAccountNumber ?? '';
      _showBankFields = (user.bankName?.isNotEmpty ?? false) ||
          (user.bankAccountNumber?.isNotEmpty ?? false);
    }
  }

  @override
  void dispose() {
    _phoneCtrl.dispose();
    _otpCtrl.dispose();
    _fullNameCtrl.dispose();
    _usernameCtrl.dispose();
    _newPasswordCtrl.dispose();
    _confirmPasswordCtrl.dispose();
    _emailCtrl.dispose();
    _bankNameCtrl.dispose();
    _bankBranchCtrl.dispose();
    _bankHolderCtrl.dispose();
    _bankAccountCtrl.dispose();
    super.dispose();
  }

  Future<void> _sendOtp() async {
    if (_phoneCtrl.text.trim().length < 7) {
      setState(() => _error = 'Enter a valid mobile number first');
      return;
    }
    setState(() {
      _sendingOtp = true;
      _error = null;
    });
    try {
      final res = await ref
          .read(authProvider.notifier)
          .requestPhoneOtp(_phoneCtrl.text.trim());
      if (mounted) {
        setState(() {
          _otpSent = true;
          _sendingOtp = false;
          _devOtpPreview = res['devOtpCode'] as String?;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _sendingOtp = false;
          _error = ApiClient.extractError(e);
        });
      }
    }
  }

  Future<void> _verifyOtp() async {
    if (_otpCtrl.text.trim().length != 6) {
      setState(() => _error = 'Enter the 6-digit verification code');
      return;
    }
    setState(() {
      _verifyingOtp = true;
      _error = null;
    });
    try {
      final token = await ref.read(authProvider.notifier).verifyPhoneOtp(
            _phoneCtrl.text.trim(),
            _otpCtrl.text.trim(),
          );
      HapticFeedback.heavyImpact();
      if (mounted) {
        setState(() {
          _otpVerificationToken = token;
          _verifyingOtp = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _verifyingOtp = false;
          _error = ApiClient.extractError(e);
        });
      }
    }
  }

  Future<void> _saveOwnerAccount() async {
    if (_otpVerificationToken == null) return;
    final user = ref.read(authProvider).user;
    final mustChange = user?.mustChangePassword ?? false;
    final newPass = _newPasswordCtrl.text;

    if (mustChange && newPass.length < 8) {
      setState(() => _error = 'Please set a new strong password (minimum 8 characters)');
      return;
    }
    if (newPass.isNotEmpty && newPass != _confirmPasswordCtrl.text) {
      setState(() => _error = 'New password and confirmation do not match');
      return;
    }

    setState(() {
      _savingProfile = true;
      _error = null;
    });

    try {
      await ref.read(authProvider.notifier).completeOwnerSecuritySetup(
            otpVerificationToken: _otpVerificationToken!,
            fullName: _fullNameCtrl.text,
            newUsername: _usernameCtrl.text,
            newPassword: newPass.isNotEmpty ? newPass : null,
            email: _emailCtrl.text,
            bankName: _showBankFields ? _bankNameCtrl.text : null,
            bankBranch: _showBankFields ? _bankBranchCtrl.text : null,
            bankAccountHolder: _showBankFields ? _bankHolderCtrl.text : null,
            bankAccountNumber: _showBankFields ? _bankAccountCtrl.text : null,
          );
      HapticFeedback.heavyImpact();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Owner credentials & security verified!')),
      );
      if (!widget.isInitialSetup) {
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _savingProfile = false;
          _error = ApiClient.extractError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final verified = _otpVerificationToken != null;
    final mustChange = ref.watch(authProvider).user?.mustChangePassword ?? false;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isInitialSetup ? 'OWNER SECURITY SETUP' : 'VERIFY & UPDATE OWNER'),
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
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 36),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Step 1: Phone OTP Security Check
              GlassCard(
                glowColor: verified ? AppColors.emerald : AppColors.crimson,
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(
                          verified ? Icons.verified_user_rounded : Icons.phonelink_lock_rounded,
                          color: verified ? AppColors.emerald : AppColors.crimson,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            verified
                                ? 'STEP 1: PHONE VERIFIED'
                                : 'STEP 1: VERIFY OWNER MOBILE NUMBER',
                            style: AppTheme.display(
                              size: 12.5,
                              color: verified ? AppColors.emerald : AppColors.crimson,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      verified
                          ? 'Your phone ${_phoneCtrl.text.trim()} is verified. You can now safely update your username, password, and details below.'
                          : 'For security, verify your owner mobile number with a 6-digit OTP before changing the default credentials.',
                      style: AppTheme.body(size: 12.5, color: AppColors.silver),
                    ),
                    if (!verified) ...[
                      const SizedBox(height: 14),
                      TextField(
                        controller: _phoneCtrl,
                        keyboardType: TextInputType.phone,
                        decoration: const InputDecoration(
                          labelText: 'Owner Mobile Number (e.g. +94771002021)',
                          prefixIcon: Icon(Icons.phone_android_rounded),
                        ),
                      ),
                      const SizedBox(height: 12),
                      NeonButton(
                        label: _otpSent ? 'Resend 6-Digit Code' : 'Send Verification Code',
                        icon: Icons.sms_outlined,
                        color: AppColors.cyan,
                        outlined: _otpSent,
                        height: 48,
                        loading: _sendingOtp,
                        onPressed: _sendOtp,
                      ),
                      if (_otpSent) ...[
                        const SizedBox(height: 14),
                        if (_devOtpPreview != null)
                          Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              color: AppColors.cyan.withValues(alpha: 0.14),
                              border: Border.all(color: AppColors.cyan.withValues(alpha: 0.6)),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.key_rounded, color: AppColors.cyan, size: 18),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Verification Code: $_devOtpPreview',
                                    style: AppTheme.mono(size: 13.5, color: AppColors.cyan),
                                  ),
                                ),
                                TextButton(
                                  onPressed: () => setState(() => _otpCtrl.text = _devOtpPreview!),
                                  child: const Text('Auto-Fill'),
                                ),
                              ],
                            ),
                          ),
                        TextField(
                          controller: _otpCtrl,
                          keyboardType: TextInputType.number,
                          maxLength: 6,
                          decoration: const InputDecoration(
                            labelText: 'Enter 6-Digit OTP Code',
                            prefixIcon: Icon(Icons.pin_outlined),
                            counterText: '',
                          ),
                        ),
                        const SizedBox(height: 12),
                        NeonButton(
                          label: 'Verify Owner Number',
                          icon: Icons.verified_rounded,
                          color: AppColors.emerald,
                          loading: _verifyingOtp,
                          onPressed: _verifyOtp,
                        ),
                      ],
                    ],
                  ],
                ),
              ).animate().fadeIn(duration: 300.ms),

              // Step 2: Update Credentials & Optional Bank Details
              if (verified) ...[
                const SizedBox(height: 16),
                GlassCard(
                  glowColor: AppColors.cyan,
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'STEP 2: UPDATE OWNER CREDENTIALS',
                        style: AppTheme.display(size: 12.5, color: AppColors.cyan),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: _fullNameCtrl,
                        decoration: const InputDecoration(labelText: 'Owner Full Name'),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _usernameCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Owner Username (Keep or customize)',
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _emailCtrl,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(
                          labelText: 'Owner Email (Optional — for alerts & receipts)',
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _newPasswordCtrl,
                        obscureText: true,
                        decoration: InputDecoration(
                          labelText: mustChange
                              ? 'New Strong Password (Required, min 8 chars)'
                              : 'New Password (Optional, min 8 chars)',
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _confirmPasswordCtrl,
                        obscureText: true,
                        decoration: const InputDecoration(labelText: 'Confirm New Password'),
                      ),
                      const SizedBox(height: 14),
                      // Optional Bank Details Toggle
                      InkWell(
                        onTap: () => setState(() => _showBankFields = !_showBankFields),
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            color: AppColors.voidBlack.withValues(alpha: 0.5),
                            border: Border.all(color: AppColors.glassBorder),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.account_balance_outlined,
                                  size: 18, color: AppColors.amber),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Bank Settlement Details (Optional)',
                                  style: AppTheme.body(size: 13, weight: FontWeight.w600),
                                ),
                              ),
                              Icon(
                                _showBankFields
                                    ? Icons.keyboard_arrow_up_rounded
                                    : Icons.keyboard_arrow_down_rounded,
                                color: AppColors.silver,
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (_showBankFields) ...[
                        const SizedBox(height: 12),
                        TextField(
                          controller: _bankNameCtrl,
                          decoration: const InputDecoration(labelText: 'Bank Name (Optional)'),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _bankBranchCtrl,
                          decoration: const InputDecoration(labelText: 'Bank Branch (Optional)'),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _bankHolderCtrl,
                          decoration:
                              const InputDecoration(labelText: 'Account Holder Name (Optional)'),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _bankAccountCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'Account Number (Optional)'),
                        ),
                      ],
                      const SizedBox(height: 18),
                      NeonButton(
                        label: 'Save & Enter Command Center',
                        icon: Icons.shield_rounded,
                        color: AppColors.emerald,
                        loading: _savingProfile,
                        onPressed: _saveOwnerAccount,
                      ),
                    ],
                  ),
                ).animate().fadeIn(duration: 300.ms).slideY(begin: 0.05, end: 0),
              ],

              if (_error != null) ...[
                const SizedBox(height: 14),
                Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: AppTheme.body(size: 13, color: AppColors.crimson),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
