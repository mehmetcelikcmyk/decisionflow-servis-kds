import 'package:flutter/material.dart';

import '../models/kds_models.dart';
import '../state/kds_controller.dart';
import '../theme/app_theme.dart';

/// Sade giriş ekranı.
///
/// Her rol için en fazla iki alan vardır. Kapasite, okul ve öğrenci listesi
/// gibi kurulum işleri giriş sonrasında şoför menüsündeki "Servis Ayarları"
/// bölümüne taşındı. Veli ilk girişte küçük bir bağlantıyla etkinleştirme
/// adımına geçer.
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

  void _submit() {
    setState(() => _formError = null);

    final String? error;
    if (_selectedRole == UserRole.driver) {
      error = widget.controller.loginAsDriver(
        plateOrCode: _driverPlateController.text,
        pin: _driverPinController.text,
      );
    } else if (_isActivationMode) {
      error = widget.controller.activateRegisteredParent(
        studentCode: _parentIdController.text,
        parentPhone: _parentPhoneController.text,
        newPin: _parentPinController.text,
      );
    } else {
      error = widget.controller.loginAsParent(
        studentCodeOrPhone: _parentIdController.text,
        pin: _parentPinController.text,
      );
    }

    if (error != null) {
      setState(() => _formError = error);
    }
  }

  void _quickDemoDriver() {
    _driverPlateController.text = '27 S 1042';
    _driverPinController.text = '1234';
    setState(() {
      _selectedRole = UserRole.driver;
      _formError = null;
    });
    _submit();
  }

  void _quickDemoParent() {
    _parentIdController.text = '1001';
    _parentPinController.text = '1234';
    setState(() {
      _selectedRole = UserRole.parent;
      _isActivationMode = false;
      _formError = null;
    });
    _submit();
  }

  void _selectRole(UserRole role) {
    setState(() {
      _selectedRole = role;
      _isActivationMode = false;
      _formError = null;
    });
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
          tooltip: _obscurePin ? 'Şifreyi göster' : 'Şifreyi gizle',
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
          label: 'Servis plakası',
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
        keyboardType: TextInputType.number,
        textInputAction: TextInputAction.next,
        decoration: _fieldDecoration(
          label: 'Öğrenci numarası',
          hint: 'Örn: 1001',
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
            label: 'Okula kayıtlı veli telefonu',
            hint: '0532 100 10 01',
            icon: Icons.phone_outlined,
          ),
        ),
      ],
      const SizedBox(height: 14),
      _pinField(
        fieldKey: const Key('parent_pin_field'),
        controller: _parentPinController,
        label: _isActivationMode ? 'Yeni şifre belirleyin' : 'Şifre',
        hint: _isActivationMode ? 'En az 4 hane' : null,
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
        crossAxisAlignment: CrossAxisAlignment.start,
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
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 84,
                      height: 84,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(22),
                        boxShadow: [
                          BoxShadow(
                            color: AppTheme.primaryDark.withValues(alpha: 0.25),
                            blurRadius: 18,
                            offset: const Offset(0, 8),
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
                  const SizedBox(height: 14),
                  const Text(
                    'GüvenServis',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 25,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.textPrimary,
                      letterSpacing: -0.4,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Okul servisinizi tek ekrandan takip edin',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 24),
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
                  const SizedBox(height: 16),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (!isDriver && _isActivationMode) ...[
                            const Text(
                              'Hesabınızı etkinleştirin',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'Öğrenci numaranızı ve okula kayıtlı telefonunuzu girin, kendi şifrenizi belirleyin.',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: AppTheme.textSecondary,
                                height: 1.35,
                              ),
                            ),
                            const SizedBox(height: 14),
                          ],
                          ...(isDriver ? _driverFields() : _parentFields()),
                          if (_formError != null) ...[
                            const SizedBox(height: 14),
                            _errorBanner(_formError!),
                          ],
                          const SizedBox(height: 18),
                          FilledButton(
                            key: const Key('login_submit_button'),
                            onPressed: _submit,
                            child: Text(
                              !isDriver && _isActivationMode
                                  ? 'Etkinleştir ve Giriş Yap'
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
                                    ? 'Zaten şifrem var, giriş yap'
                                    : 'İlk kez mi giriyorsunuz? Hesabımı etkinleştir',
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 4,
                    children: [
                      const Text(
                        'Sunum için',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                      TextButton(
                        key: const Key('quick_demo_driver'),
                        onPressed: _quickDemoDriver,
                        child: const Text('Şoför demosu'),
                      ),
                      const Text(
                        '•',
                        style: TextStyle(color: AppTheme.textSecondary),
                      ),
                      TextButton(
                        key: const Key('quick_demo_parent'),
                        onPressed: _quickDemoParent,
                        child: const Text('Veli demosu'),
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
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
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
