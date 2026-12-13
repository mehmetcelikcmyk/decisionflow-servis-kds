import 'package:flutter/material.dart';

import '../models/kds_models.dart';
import '../state/kds_controller.dart';
import '../theme/app_theme.dart';
import 'register_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.controller});

  final KdsController controller;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  UserRole _selectedRole = UserRole.driver;
  bool _isActivationMode = false;
  bool _obscurePin = true;
  bool _isSubmitting = false;
  String? _formError;

  final _driverPlateController = TextEditingController();
  final _driverPinController = TextEditingController();
  final _parentIdController = TextEditingController();
  final _parentPhoneController = TextEditingController();
  final _parentPinController = TextEditingController();

  @override
  void dispose() {
    _driverPlateController.dispose();
    _driverPinController.dispose();
    _parentIdController.dispose();
    _parentPhoneController.dispose();
    _parentPinController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _formError = null;
      _isSubmitting = true;
    });

    String? error;
    if (_selectedRole == UserRole.driver) {
      error = await widget.controller.loginDriverAccount(
        plateOrPhone: _driverPlateController.text,
        pin: _driverPinController.text,
      );
    } else if (_isActivationMode) {
      error = widget.controller.activateRegisteredParent(
        studentCode: _parentIdController.text,
        parentPhone: _parentPhoneController.text,
        newPin: _parentPinController.text,
      );
    } else {
      error = await widget.controller.loginParentAccount(
        phoneOrCode: _parentIdController.text,
        pin: _parentPinController.text,
      );
    }

    if (!mounted) return;
    setState(() {
      _isSubmitting = false;
      _formError = error;
    });
  }

  void _quickDemoDriver() {
    _driverPlateController.text = '27 S 1042';
    _driverPinController.text = '1234';
    setState(() {
      _selectedRole = UserRole.driver;
      _formError = null;
    });
    widget.controller.loginAsDriver(plateOrCode: '27 S 1042', pin: '1234');
  }

  void _quickDemoParent() {
    _parentIdController.text = '1001';
    _parentPinController.text = '1234';
    setState(() {
      _selectedRole = UserRole.parent;
      _isActivationMode = false;
      _formError = null;
    });
    widget.controller.loginAsParent(studentCodeOrPhone: '1001', pin: '1234');
  }

  void _selectRole(UserRole role) {
    setState(() {
      _selectedRole = role;
      _isActivationMode = false;
      _formError = null;
    });
  }

  void _openRegisterScreen() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RegisterScreen(
          controller: widget.controller,
          initialRole: _selectedRole,
        ),
      ),
    );
  }

  InputDecoration _fieldDecoration({
    required String label,
    required IconData icon,
    String? hint,
    Widget? suffix,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: Icon(icon, size: 20),
      suffixIcon: suffix,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    );
  }

  Widget _pinField({
    required Key fieldKey,
    required TextEditingController controller,
    required String label,
    String? hint,
  }) {
    return TextField(
      key: fieldKey,
      controller: controller,
      obscureText: _obscurePin,
      keyboardType: TextInputType.number,
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => _submit(),
      decoration: _fieldDecoration(
        label: label,
        hint: hint,
        icon: Icons.lock_outline,
        suffix: IconButton(
          onPressed: () => setState(() => _obscurePin = !_obscurePin),
          icon: Icon(
            _obscurePin
                ? Icons.visibility_outlined
                : Icons.visibility_off_outlined,
            size: 20,
          ),
        ),
      ),
    );
  }

  List<Widget> _driverFields() {
    return [
      TextField(
        key: const Key('driver_plate_field'),
        controller: _driverPlateController,
        textCapitalization: TextCapitalization.characters,
        textInputAction: TextInputAction.next,
        decoration: _fieldDecoration(
          label: 'Plaka veya Telefon',
          hint: '27 S 1042',
          icon: Icons.directions_bus_rounded,
        ),
      ),
      const SizedBox(height: 14),
      _pinField(
        fieldKey: const Key('driver_pin_field'),
        controller: _driverPinController,
        label: 'Şifre',
      ),
    ];
  }

  List<Widget> _parentFields() {
    return [
      TextField(
        key: const Key('parent_student_code_field'),
        controller: _parentIdController,
        keyboardType: TextInputType.phone,
        textInputAction: TextInputAction.next,
        decoration: _fieldDecoration(
          label: _isActivationMode
              ? 'Öğrenci Numarası'
              : 'Telefon veya Öğrenci No',
          hint: _isActivationMode ? '1001' : '0532 100 10 01',
          icon: Icons.badge_outlined,
        ),
      ),
      if (_isActivationMode) ...[
        const SizedBox(height: 14),
        TextField(
          key: const Key('parent_phone_field'),
          controller: _parentPhoneController,
          keyboardType: TextInputType.phone,
          textInputAction: TextInputAction.next,
          decoration: _fieldDecoration(
            label: 'Kayıtlı Veli Telefonu',
            hint: '0532 100 10 01',
            icon: Icons.phone_outlined,
          ),
        ),
      ],
      const SizedBox(height: 14),
      _pinField(
        fieldKey: const Key('parent_pin_field'),
        controller: _parentPinController,
        label: _isActivationMode ? 'Yeni Şifre' : 'Şifre',
      ),
    ];
  }

  Widget _errorBanner(String message) {
    return Container(
      key: const Key('login_error_banner'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF5F5),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.emergencyRed.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.error_outline_rounded,
            color: AppTheme.emergencyRed,
            size: 19,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                fontSize: 12.5,
                color: AppTheme.emergencyRedDark,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDriver = _selectedRole == UserRole.driver;

    return Scaffold(
      backgroundColor: AppTheme.scaffoldBg,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 78,
                      height: 78,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(22),
                        boxShadow: [
                          BoxShadow(
                            color: AppTheme.primaryDark.withValues(alpha: 0.22),
                            blurRadius: 16,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(22),
                        child: Image.asset(
                          'assets/app_logo.png',
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'GüvenServis',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.textPrimary,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppTheme.cardBorder),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: _RoleTabButton(
                            buttonKey: const Key('role_tab_driver'),
                            icon: Icons.directions_bus_filled_rounded,
                            label: 'Şoför',
                            selected: isDriver,
                            onTap: () => _selectRole(UserRole.driver),
                          ),
                        ),
                        Expanded(
                          child: _RoleTabButton(
                            buttonKey: const Key('role_tab_parent'),
                            icon: Icons.family_restroom_rounded,
                            label: 'Veli',
                            selected: !isDriver,
                            onTap: () => _selectRole(UserRole.parent),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          ...(isDriver ? _driverFields() : _parentFields()),
                          if (_formError != null) ...[
                            const SizedBox(height: 12),
                            _errorBanner(_formError!),
                          ],
                          const SizedBox(height: 16),
                          FilledButton(
                            key: const Key('login_submit_button'),
                            onPressed: _isSubmitting ? null : _submit,
                            child: Text(
                              !isDriver && _isActivationMode
                                  ? 'Şifre Belirle ve Giriş Yap'
                                  : 'Giriş Yap',
                            ),
                          ),
                          if (!isDriver)
                            TextButton(
                              key: const Key('parent_mode_toggle'),
                              onPressed: () => setState(() {
                                _isActivationMode = !_isActivationMode;
                                _formError = null;
                              }),
                              child: Text(
                                _isActivationMode
                                    ? 'Şifremle Giriş Yap'
                                    : 'Okul Ataması İlk Şifre',
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Card(
                    color: Colors.white,
                    child: InkWell(
                      key: const Key('open_register_screen_button'),
                      borderRadius: BorderRadius.circular(16),
                      onTap: _openRegisterScreen,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.person_add_alt_1_rounded,
                              color: AppTheme.primaryBlue,
                              size: 20,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                isDriver
                                    ? 'Yeni Servis Hesabı Oluştur'
                                    : 'Davet Kodu ile Veli Kaydı',
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.textPrimary,
                                ),
                              ),
                            ),
                            const Text(
                              'Kayıt Ol',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.primaryBlue,
                              ),
                            ),
                            const SizedBox(width: 4),
                            const Icon(
                              Icons.arrow_forward_rounded,
                              size: 16,
                              color: AppTheme.primaryBlue,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          key: const Key('quick_demo_driver'),
                          onPressed: _quickDemoDriver,
                          child: const Text('Şoför Demo'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton(
                          key: const Key('quick_demo_parent'),
                          onPressed: _quickDemoParent,
                          child: const Text('Veli Demo'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RoleTabButton extends StatelessWidget {
  const _RoleTabButton({
    required this.buttonKey,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final Key buttonKey;
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppTheme.primaryBlue : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        key: buttonKey,
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 18,
                color: selected ? Colors.white : AppTheme.textSecondary,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: selected ? Colors.white : AppTheme.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
