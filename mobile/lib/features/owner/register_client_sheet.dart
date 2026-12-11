import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../../core/network/api_client.dart';
import '../../core/providers/auth_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/neon_button.dart';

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
            'Share these app login credentials with ${client['fullName']}:',
            style: AppTheme.body(size: 12.5, color: AppColors.silver),
          ),
          const SizedBox(height: 14),
          _buildCredLine('Card Number', '${client['cardNumber']}', AppColors.cyan),
          const SizedBox(height: 8),
          _buildCredLine('Username', '${creds['username']}', AppColors.white),
          const SizedBox(height: 8),
          _buildCredLine('Temp Password', '${creds['temporaryPassword']}', AppColors.emerald),
        ],
      ),
      actions: [
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(backgroundColor: AppColors.crimson),
          onPressed: () {
            Clipboard.setData(ClipboardData(
              text:
                  'Welcome to BODY LABS FITNESS NETWORK!\nCard No: ${client['cardNumber']}\nUsername: ${creds['username']}\nTemporary Password: ${creds['temporaryPassword']}',
            ));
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
  final _cardNumber = TextEditingController();
  final _monthlyFee = TextEditingController();
  final _username = TextEditingController();
  final _password = TextEditingController();
  String? _branchId;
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
      final data = res.data as Map<String, dynamic>;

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
                'Capture face photo for Month-End Unpaid Radar & issue client app credentials.',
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
                      decoration: const InputDecoration(labelText: 'Phone Number'),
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
                controller: _cardNumber,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  labelText: 'Card / Register Number (Leave blank to auto-generate)',
                  hintText: 'e.g. BL-CMB-0010',
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _username,
                      decoration: const InputDecoration(
                        labelText: 'Login Username (Auto)',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _password,
                      decoration: const InputDecoration(
                        labelText: 'Initial Pass (Auto)',
                      ),
                    ),
                  ),
                ],
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: AppTheme.body(size: 12.5, color: AppColors.crimson)),
              ],
              const SizedBox(height: 18),
              NeonButton(
                label: 'Register Client & Issue Login',
                icon: Icons.how_to_reg_rounded,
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
