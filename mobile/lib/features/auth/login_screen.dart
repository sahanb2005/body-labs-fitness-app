import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/network/api_client.dart';
import '../../core/providers/auth_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/futuristic_background.dart';
import '../../shared/widgets/glass_card.dart';
import '../../shared/widgets/neon_button.dart';
import 'owner_register_screen.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _identifierCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  bool _obscure = true;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _identifierCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await ref.read(authProvider.notifier).login(
            _identifierCtrl.text,
            _passwordCtrl.text,
          );
    } catch (e) {
      if (mounted) {
        setState(() => _error = ApiClient.extractError(e));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _fillDemo(String user, String pass) {
    _identifierCtrl.text = user;
    _passwordCtrl.text = pass;
    setState(() => _error = null);
  }

  void _openServerConfigDialog() {
    final api = ref.read(apiClientProvider);
    final urlCtrl = TextEditingController(text: api.baseUrl);
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('SERVER ENDPOINT', style: AppTheme.display(size: 15)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Use http://10.0.2.2:4000 for Android Emulator, or your PC LAN IP (e.g. http://192.168.1.10:4000) on a physical device.',
              style: AppTheme.body(size: 12, color: AppColors.silver),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: urlCtrl,
              decoration: const InputDecoration(
                labelText: 'Backend API Base URL',
                hintText: 'http://10.0.2.2:4000',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.crimson),
            onPressed: () async {
              await api.updateBaseUrl(urlCtrl.text);
              if (ctx.mounted) Navigator.of(ctx).pop();
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('API URL updated to ${api.baseUrl}')),
                );
              }
            },
            child: const Text('Save', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: FuturisticBackground(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(
                  children: [
                    if (kDebugMode)
                      Align(
                        alignment: Alignment.centerRight,
                        child: IconButton(
                          tooltip: 'API Server Settings (Debug Only)',
                          onPressed: _openServerConfigDialog,
                          icon: const Icon(Icons.settings_ethernet_rounded,
                              color: AppColors.silver),
                        ),
                      ),
                    // Emblem with Crimson Halo
                    Container(
                      width: 118,
                      height: 118,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: AppColors.crimson.withValues(alpha: 0.7),
                          width: 2,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.crimson.withValues(alpha: 0.35),
                            blurRadius: 30,
                          ),
                        ],
                      ),
                      child: ClipOval(
                        child: Image.asset(
                          'assets/images/body_labs_logo.png',
                          fit: BoxFit.cover,
                        ),
                      ),
                    ).animate().scale(duration: 500.ms, curve: Curves.easeOutBack),
                    const SizedBox(height: 18),
                    Text(
                      'BODY LABS',
                      style: AppTheme.display(
                        size: 26,
                        color: AppColors.crimson,
                        letterSpacing: 3.6,
                      ),
                    ).animate().fadeIn(delay: 120.ms),
                    const SizedBox(height: 4),
                    Text(
                      'FITNESS NETWORK • ACCESS TERMINAL',
                      style: AppTheme.mono(size: 10.5, color: AppColors.silver),
                    ).animate().fadeIn(delay: 200.ms),
                    const SizedBox(height: 26),
                    GlassCard(
                      padding: const EdgeInsets.all(22),
                      glowColor: AppColors.crimson,
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'SIGN IN',
                              style: AppTheme.display(size: 15, letterSpacing: 1.8),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Gym Owners & Registered Athletes use one unified secure portal.',
                              style: AppTheme.body(size: 12.5, color: AppColors.silver),
                            ),
                            const SizedBox(height: 20),
                            TextFormField(
                              controller: _identifierCtrl,
                              textInputAction: TextInputAction.next,
                              decoration: const InputDecoration(
                                labelText: 'Username or Email',
                                prefixIcon: Icon(Icons.person_outline_rounded),
                              ),
                              validator: (v) =>
                                  (v == null || v.trim().isEmpty) ? 'Enter username or email' : null,
                            ),
                            const SizedBox(height: 14),
                            TextFormField(
                              controller: _passwordCtrl,
                              obscureText: _obscure,
                              textInputAction: TextInputAction.done,
                              onFieldSubmitted: (_) => _submit(),
                              decoration: InputDecoration(
                                labelText: 'Password',
                                prefixIcon: const Icon(Icons.lock_outline_rounded),
                                suffixIcon: IconButton(
                                  onPressed: () => setState(() => _obscure = !_obscure),
                                  icon: Icon(
                                    _obscure
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined,
                                  ),
                                ),
                              ),
                              validator: (v) =>
                                  (v == null || v.isEmpty) ? 'Enter your password' : null,
                            ),
                            if (_error != null) ...[
                              const SizedBox(height: 14),
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(12),
                                  color: AppColors.crimson.withValues(alpha: 0.14),
                                  border: Border.all(
                                    color: AppColors.crimson.withValues(alpha: 0.6),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(Icons.error_outline,
                                        color: AppColors.crimson, size: 18),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        _error!,
                                        style: AppTheme.body(
                                          size: 12.5,
                                          color: AppColors.white,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                            const SizedBox(height: 20),
                            NeonButton(
                              label: 'Authenticate',
                              icon: Icons.fingerprint_rounded,
                              loading: _loading,
                              onPressed: _submit,
                            ),
                            const SizedBox(height: 14),
                            NeonButton(
                              label: 'Register New Gym Owner',
                              icon: Icons.add_business_rounded,
                              outlined: true,
                              color: AppColors.silver,
                              height: 48,
                              onPressed: _loading
                                  ? null
                                  : () {
                                      Navigator.of(context).push(
                                        MaterialPageRoute(
                                          builder: (_) => const OwnerRegisterScreen(),
                                        ),
                                      );
                                    },
                            ),
                          ],
                        ),
                      ),
                    ).animate().fadeIn(delay: 250.ms).slideY(begin: 0.08, end: 0),
                    if (kDebugMode) ...[
                      const SizedBox(height: 18),
                      // Quick Demo Credential Chips (Debug builds only — hidden in Play/App Store releases)
                      GlassCard(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'QUICK DEMO ACCESS (DEBUG ONLY)',
                              style: AppTheme.mono(size: 10, color: AppColors.silver),
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                _demoChip('Owner Portal', 'owner', 'Owner@2026!', AppColors.crimson),
                                _demoChip('Client (Due)', 'dilshan', 'Client@2026!', AppColors.amber),
                                _demoChip('Client (Paid)', 'kasun', 'Client@2026!', AppColors.emerald),
                              ],
                            ),
                          ],
                        ),
                      ).animate().fadeIn(delay: 380.ms),
                    ],
                    const SizedBox(height: 18),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 14,
                      runSpacing: 4,
                      children: [
                        _legalLink('Privacy Policy', '/privacy'),
                        _legalLink('Terms', '/terms'),
                        _legalLink('Refund Policy', '/refund-policy'),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _legalLink(String label, String path) {
    return GestureDetector(
      onTap: () async {
        final base = ref.read(apiClientProvider).baseUrl;
        final uri = Uri.tryParse('$base$path');
        if (uri != null && await canLaunchUrl(uri)) {
          await launchUrl(uri, mode: LaunchMode.externalApplication);
        }
      },
      child: Text(
        label,
        style: AppTheme.body(size: 11.5, color: AppColors.slate).copyWith(
          decoration: TextDecoration.underline,
          decorationColor: AppColors.slate,
        ),
      ),
    );
  }

  Widget _demoChip(String label, String u, String p, Color color) {
    return InkWell(
      onTap: () => _fillDemo(u, p),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: color.withValues(alpha: 0.14),
          border: Border.all(color: color.withValues(alpha: 0.5)),
        ),
        child: Text(
          label,
          style: AppTheme.body(size: 11.5, color: color, weight: FontWeight.w700),
        ),
      ),
    );
  }
}
