import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/network/api_client.dart';
import '../../core/providers/auth_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/neon_button.dart';

String _formatIntlSriLankaPhone(String rawPhone) {
  final digits = rawPhone.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.startsWith('0')) return '94${digits.substring(1)}';
  if (digits.startsWith('94')) return digits;
  return '94$digits';
}

String _buildCredentialsMessage({
  required String fullName,
  required String cardNumber,
  required String username,
  required String tempPassword,
}) {
  return 'Welcome to BODY LABS FITNESS NETWORK, $fullName!\n\n'
      'Your gym app account is now active:\n'
      '• Card / Register No: $cardNumber\n'
      '• Username: $username\n'
      '• Temporary Password: $tempPassword\n\n'
      'Please log in to the BODY LABS app to update your profile & set your private password. See you on the floor!';
}

Future<bool> _launchWhatsAppCredentials({
  required String phone,
  required String message,
}) async {
  final intlPhone = _formatIntlSriLankaPhone(phone);
  final uri = Uri.parse('https://wa.me/$intlPhone?text=${Uri.encodeComponent(message)}');
  if (await canLaunchUrl(uri)) {
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }
  return false;
}

Future<bool> _launchEmailCredentials({
  required String email,
  required String message,
}) async {
  final uri = Uri(
    scheme: 'mailto',
    path: email,
    queryParameters: {
      'subject': 'Welcome to BODY LABS FITNESS NETWORK — Your App Login Credentials',
      'body': message,
    },
  );
  if (await canLaunchUrl(uri)) {
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }
  return false;
}

Future<bool> showRegisterClientSheet(BuildContext context, WidgetRef ref) async {
  final auth = ref.read(authProvider);
  if (auth.ownedBranches.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Please create a gym branch first.')),
    );
    return false;
  }

  final res = await showModalBottomSheet<Map<String, dynamic>>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => const _RegisterClientModal(),
  );
  if (res == null || !context.mounted) return false;

  final client = res['client'] as Map<String, dynamic>;
  final creds = res['credentials'] as Map<String, dynamic>;
  final sendChannel = (res['sendChannel'] as String?) ?? 'WHATSAPP';
  final fullName = '${client['fullName']}';
  final phone = '${client['phone'] ?? ''}';
  final email = '${client['email'] ?? ''}'.trim();
  final cardNumber = '${client['cardNumber']}';
  final username = '${creds['username']}';
  final tempPassword = '${creds['temporaryPassword']}';

  final message = _buildCredentialsMessage(
    fullName: fullName,
    cardNumber: cardNumber,
    username: username,
    tempPassword: tempPassword,
  );

  // Immediately auto-dispatch via Owner's WhatsApp / Email upon registration confirmation!
  bool autoDispatched = false;
  if (sendChannel == 'WHATSAPP' || sendChannel == 'BOTH') {
    autoDispatched = await _launchWhatsAppCredentials(phone: phone, message: message);
  }
  if ((sendChannel == 'EMAIL' || sendChannel == 'BOTH') && email.isNotEmpty) {
    final emailSent = await _launchEmailCredentials(email: email, message: message);
    autoDispatched = autoDispatched || emailSent;
  }

  if (!context.mounted) return true;
  final messenger = ScaffoldMessenger.of(context);

  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Row(
        children: [
          const Icon(Icons.verified_user_rounded, color: AppColors.emerald),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'MEMBER REGISTERED',
              style: AppTheme.display(size: 14, color: AppColors.emerald),
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            autoDispatched
                ? 'Credentials prepared & opened in your ${sendChannel == 'EMAIL' ? 'Email' : 'WhatsApp'} for $fullName:'
                : 'Send these login credentials to $fullName:',
            style: AppTheme.body(size: 12.5, color: AppColors.silver),
          ),
          const SizedBox(height: 14),
          _buildCredLine('Card Number', cardNumber, AppColors.cyan),
          const SizedBox(height: 8),
          _buildCredLine('Username', username, AppColors.white),
          const SizedBox(height: 8),
          _buildCredLine('Temp Password', tempPassword, AppColors.emerald),
        ],
      ),
      actions: [
        TextButton.icon(
          onPressed: () => _launchWhatsAppCredentials(phone: phone, message: message),
          icon: const Icon(Icons.chat_rounded, size: 17, color: AppColors.emerald),
          label: const Text('WhatsApp', style: TextStyle(color: AppColors.emerald)),
        ),
        if (email.isNotEmpty)
          TextButton.icon(
            onPressed: () => _launchEmailCredentials(email: email, message: message),
            icon: const Icon(Icons.email_outlined, size: 17, color: AppColors.cyan),
            label: const Text('Email', style: TextStyle(color: AppColors.cyan)),
          ),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(backgroundColor: AppColors.crimson),
          onPressed: () {
            Clipboard.setData(ClipboardData(text: message));
            Navigator.of(ctx).pop();
            messenger.showSnackBar(
              const SnackBar(content: Text('Member login credentials copied!')),
            );
          },
          icon: const Icon(Icons.copy_rounded, size: 17, color: Colors.white),
          label: const Text('Copy & Done', style: TextStyle(color: Colors.white)),
        ),
      ],
    ),
  );
  return true;
}

Widget _buildCredLine(String k, String v, Color color) {
  return Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(12),
      color: AppColors.voidBlack,
      border: Border.all(color: AppColors.glassBorder),
    ),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(k, style: AppTheme.body(size: 12, color: AppColors.silver)),
        const SizedBox(width: 10),
        Flexible(
          child: SelectableText(
            v,
            textAlign: TextAlign.right,
            style: AppTheme.mono(size: 13, color: color),
          ),
        ),
      ],
    ),
  );
}

class _RegisterClientModal extends ConsumerStatefulWidget {
  const _RegisterClientModal();

  @override
  ConsumerState<_RegisterClientModal> createState() => _RegisterClientModalState();
}

class _RegisterClientModalState extends ConsumerState<_RegisterClientModal> {
  final _formKey = GlobalKey<FormState>();
  final _fullName = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _cardNumber = TextEditingController();
  final _monthlyFee = TextEditingController();
  final _username = TextEditingController();
  final _password = TextEditingController();
  String? _branchId;
  String _sendChannel = 'WHATSAPP'; // WHATSAPP | EMAIL | BOTH
  XFile? _pickedFace;
  Uint8List? _faceBytes;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final auth = ref.read(authProvider);
    final initialBranch = auth.selectedBranchId != null
        ? auth.ownedBranches.firstWhere(
            (b) => b.id == auth.selectedBranchId,
            orElse: () => auth.ownedBranches.first,
          )
        : auth.ownedBranches.first;
    _branchId = initialBranch.id;
    _monthlyFee.text = '${initialBranch.defaultMonthlyFeeLkr}';
  }

  @override
  void dispose() {
    _fullName.dispose();
    _phone.dispose();
    _email.dispose();
    _cardNumber.dispose();
    _monthlyFee.dispose();
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final picker = ImagePicker();
      final img = await picker.pickImage(
        source: source,
        maxWidth: 900,
        maxHeight: 900,
        imageQuality: 85,
      );
      if (img != null) {
        final bytes = await img.readAsBytes();
        if (mounted) {
          setState(() {
            _pickedFace = img;
            _faceBytes = bytes;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'Could not pick photo: $e');
      }
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() || _branchId == null) return;
    if ((_sendChannel == 'EMAIL' || _sendChannel == 'BOTH') && _email.text.trim().isEmpty) {
      setState(() => _error = 'Enter member email to send credentials via Email');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final api = ref.read(apiClientProvider);
      final map = <String, dynamic>{
        'branchId': _branchId,
        'fullName': _fullName.text.trim(),
        'phone': _phone.text.trim(),
        if (_email.text.trim().isNotEmpty) 'email': _email.text.trim(),
        if (_cardNumber.text.trim().isNotEmpty) 'cardNumber': _cardNumber.text.trim(),
        if (_monthlyFee.text.trim().isNotEmpty)
          'monthlyFeeLkr': int.tryParse(_monthlyFee.text.trim()),
        if (_username.text.trim().isNotEmpty) 'username': _username.text.trim(),
        if (_password.text.trim().isNotEmpty) 'password': _password.text.trim(),
      };

      if (_faceBytes != null && _pickedFace != null) {
        final name = _pickedFace!.name.isNotEmpty ? _pickedFace!.name : 'face.jpg';
        final lower = name.toLowerCase();
        final subtype = lower.endsWith('.png')
            ? 'png'
            : lower.endsWith('.webp')
                ? 'webp'
                : 'jpeg';
        map['faceImage'] = MultipartFile.fromBytes(
          _faceBytes!,
          filename: name,
          contentType: DioMediaType('image', subtype),
        );
      }

      final formData = FormData.fromMap(map);
      final res = await api.dio.post('/api/clients', data: formData);
      final data = Map<String, dynamic>.from(res.data as Map);
      data['sendChannel'] = _sendChannel;

      HapticFeedback.heavyImpact();
      if (!mounted) return;
      Navigator.of(context).pop(data);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = ApiClient.extractError(e);
        });
      }
    }
  }

  Widget _channelChip(String label, String value, IconData icon) {
    final active = _sendChannel == value;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _sendChannel = value),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            color: active ? AppColors.emerald.withValues(alpha: 0.18) : AppColors.obsidianCard,
            border: Border.all(color: active ? AppColors.emerald : AppColors.glassBorder),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 15, color: active ? AppColors.emerald : AppColors.silver),
              const SizedBox(width: 5),
              Text(
                label,
                style: AppTheme.body(
                  size: 11.5,
                  weight: FontWeight.w700,
                  color: active ? AppColors.white : AppColors.silver,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final branches = ref.watch(authProvider).ownedBranches;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        18,
        20,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('REGISTER NEW CLIENT', style: AppTheme.display(size: 16)),
              const SizedBox(height: 4),
              Text(
                'Confirming automatically opens your WhatsApp / Email to send the member their username & password.',
                style: AppTheme.body(size: 12, color: AppColors.silver),
              ),
              const SizedBox(height: 16),
              // Face Photo Picker
              Row(
                children: [
                  Container(
                    width: 78,
                    height: 78,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      color: AppColors.obsidianElevated,
                      border: Border.all(
                        color: _faceBytes != null ? AppColors.emerald : AppColors.crimson,
                        width: 1.5,
                      ),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: _faceBytes != null
                          ? Image.memory(_faceBytes!, fit: BoxFit.cover)
                          : const Icon(Icons.face_retouching_natural_rounded,
                              size: 36, color: AppColors.silver),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () => _pickImage(ImageSource.camera),
                          icon: const Icon(Icons.camera_alt_rounded, size: 17),
                          label: const Text('Capture Face Photo'),
                        ),
                        const SizedBox(height: 6),
                        OutlinedButton.icon(
                          onPressed: () => _pickImage(ImageSource.gallery),
                          icon: const Icon(Icons.photo_library_rounded, size: 17),
                          label: const Text('Upload From Gallery'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                initialValue: _branchId,
                dropdownColor: AppColors.obsidianElevated,
                decoration: const InputDecoration(labelText: 'Gym Branch'),
                items: branches
                    .map((b) => DropdownMenuItem(value: b.id, child: Text('${b.name} (${b.code})')))
                    .toList(),
                onChanged: (v) {
                  setState(() {
                    _branchId = v;
                    final b = branches.firstWhere((e) => e.id == v);
                    _monthlyFee.text = '${b.defaultMonthlyFeeLkr}';
                  });
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _fullName,
                decoration: const InputDecoration(labelText: 'Client Full Name'),
                validator: (v) => (v == null || v.trim().length < 2) ? 'Required' : null,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _phone,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(labelText: 'WhatsApp / Phone'),
                      validator: (v) => (v == null || v.trim().length < 7) ? 'Required' : null,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _monthlyFee,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Monthly Fee (LKR)'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Client Email (Optional — for email credentials)',
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _cardNumber,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  labelText: 'Card / Register Number (Blank = Auto)',
                  hintText: 'e.g. BL-CMB-0010',
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _username,
                      decoration: const InputDecoration(labelText: 'Login Username (Auto)'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _password,
                      decoration: const InputDecoration(labelText: 'Initial Pass (Auto)'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                'AUTO-SEND LOGIN CREDENTIALS VIA',
                style: AppTheme.mono(size: 10.5, color: AppColors.silver),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  _channelChip('WhatsApp', 'WHATSAPP', Icons.chat_rounded),
                  const SizedBox(width: 6),
                  _channelChip('Email', 'EMAIL', Icons.email_outlined),
                  const SizedBox(width: 6),
                  _channelChip('Both', 'BOTH', Icons.send_rounded),
                ],
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: AppTheme.body(size: 12.5, color: AppColors.crimson)),
              ],
              const SizedBox(height: 18),
              NeonButton(
                label: 'Confirm & Send Credentials',
                icon: Icons.send_and_archive_rounded,
                loading: _saving,
                onPressed: _submit,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
