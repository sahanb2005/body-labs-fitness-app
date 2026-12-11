import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/network/api_client.dart';
import '../../core/providers/auth_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/futuristic_background.dart';
import '../../shared/widgets/glass_card.dart';
import '../../shared/widgets/neon_button.dart';

class OwnerRegisterScreen extends ConsumerStatefulWidget {
  const OwnerRegisterScreen({super.key});

  @override
  ConsumerState<OwnerRegisterScreen> createState() => _OwnerRegisterScreenState();
}

class _OwnerRegisterScreenState extends ConsumerState<OwnerRegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _fullName = TextEditingController();
  final _username = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  final _branchName = TextEditingController();
  final _branchCode = TextEditingController();
  final _branchAddress = TextEditingController();
  final _branchFee = TextEditingController(text: '7000');
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _fullName.dispose();
    _username.dispose();
    _email.dispose();
    _phone.dispose();
    _password.dispose();
    _branchName.dispose();
    _branchCode.dispose();
    _branchAddress.dispose();
    _branchFee.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await ref.read(authProvider.notifier).registerOwner(
            fullName: _fullName.text,
            username: _username.text,
            password: _password.text,
            email: _email.text,
            phone: _phone.text,
            branchName: _branchName.text,
            branchCode: _branchCode.text,
            branchAddress: _branchAddress.text,
            branchPhone: _phone.text,
            defaultMonthlyFeeLkr: int.tryParse(_branchFee.text.trim()) ?? 6500,
          );
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() => _error = ApiClient.extractError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('OWNER REGISTRATION')),
      body: FuturisticBackground(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                GlassCard(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('1. OWNER CREDENTIALS',
                          style: AppTheme.display(size: 13, color: AppColors.crimson)),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _fullName,
                        decoration: const InputDecoration(labelText: 'Owner Full Name'),
                        validator: (v) => (v == null || v.trim().length < 2) ? 'Required' : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _username,
                        decoration: const InputDecoration(labelText: 'Username (e.g. sahan.admin)'),
                        validator: (v) => (v == null || v.trim().length < 3) ? 'Min 3 chars' : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(labelText: 'Email (Optional)'),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _phone,
                        keyboardType: TextInputType.phone,
                        decoration: const InputDecoration(labelText: 'Phone Number'),
                        validator: (v) => (v == null || v.trim().length < 7) ? 'Enter phone' : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _password,
                        obscureText: true,
                        decoration: const InputDecoration(labelText: 'Password (min 8 chars)'),
                        validator: (v) =>
                            (v == null || v.length < 8) ? 'At least 8 characters' : null,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                GlassCard(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('2. FIRST GYM BRANCH',
                          style: AppTheme.display(size: 13, color: AppColors.cyan)),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _branchName,
                        decoration: const InputDecoration(labelText: 'Branch Name'),
                        validator: (v) => (v == null || v.trim().length < 2) ? 'Required' : null,
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _branchCode,
                              textCapitalization: TextCapitalization.characters,
                              decoration: const InputDecoration(labelText: 'Code (e.g. CMB)'),
                              validator: (v) =>
                                  (v == null || v.trim().length < 2) ? '2-10 chars' : null,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextFormField(
                              controller: _branchFee,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(labelText: 'Monthly Fee (LKR)'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _branchAddress,
                        decoration: const InputDecoration(labelText: 'Branch Address'),
                        validator: (v) => (v == null || v.trim().length < 3) ? 'Required' : null,
                      ),
                    ],
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 14),
                  Text(_error!, style: AppTheme.body(color: AppColors.crimson, size: 13)),
                ],
                const SizedBox(height: 20),
                NeonButton(
                  label: 'Launch My Gym Network',
                  icon: Icons.rocket_launch_rounded,
                  loading: _loading,
                  onPressed: _submit,
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
