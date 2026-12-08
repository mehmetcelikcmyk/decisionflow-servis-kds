import 'package:flutter/material.dart';

import '../models/kds_models.dart';
import '../state/kds_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/student_management_sheet.dart';

/// İki Taraflı Kapalı Sistem Giriş Ekranı (Şoför & Veli/Öğrenci).
///
/// Serbest "Kayıt Ol" yerine yalnızca okul servis sisteminde kayıtlı
/// öğrencilerin öğrenci numarası + kayıtlı veli telefonu ile hesaplarını
/// doğrulayabildiği güvenli giriş tasarımı sunar.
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

  final _driverPlateController = TextEditingController(text: '27 S 1042');
  final _driverPinController = TextEditingController(text: '1234');
  late final TextEditingController _driverCapacityController;
  late SchoolModel _selectedSchool;

  final _parentIdController = TextEditingController();
  final _parentPhoneController = TextEditingController();
  final _parentPinController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _driverCapacityController =
        TextEditingController(text: '${widget.controller.busCapacity}');
    final matchIdx = gaziantepRealSchools
        .indexWhere((s) => s.name == widget.controller.school.name);
    _selectedSchool =
        matchIdx != -1 ? gaziantepRealSchools[matchIdx] : gaziantepRealSchools.first;
  }

  @override
  void dispose() {
    _driverPlateController.dispose();
    _driverPinController.dispose();
    _driverCapacityController.dispose();
    _parentIdController.dispose();
    _parentPhoneController.dispose();
    _parentPinController.dispose();
    super.dispose();
  }

  void _submit() {
    setState(() => _formError = null);

    String? error;
    if (_selectedRole == UserRole.driver) {
      final parsedCap = int.tryParse(_driverCapacityController.text.trim());
      if (parsedCap == null || parsedCap < 4 || parsedCap > 55) {
        setState(
          () => _formError = 'Lütfen geçerli bir otobüs kapasitesi girin (4-55 kişi).',
        );
        return;
      }
      error = widget.controller.loginAsDriver(
        plateOrCode: _driverPlateController.text,
        pin: _driverPinController.text,
        capacity: parsedCap,
        targetSchool: _selectedSchool,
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
    _parentPhoneController.text = '0532 100 10 01';
    _parentPinController.text = '1234';
    setState(() {
      _selectedRole = UserRole.parent;
      _isActivationMode = false;
      _formError = null;
    });
    _submit();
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
                  // Marka başlığı ve logo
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
                  Text(
                    'Akıllı Okul Servisi • ${widget.controller.school.name}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 24),

                  // 2 Taraflı Rol Seçici (Şoför / Veli-Öğrenci)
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
                            label: 'Şoför Girişi',
                            selected: isDriver,
                            onTap: () => setState(() {
                              _selectedRole = UserRole.driver;
                              _formError = null;
                            }),
                          ),
                        ),
                        Expanded(
                          child: _RoleTabButton(
                            buttonKey: const Key('role_tab_parent'),
                            icon: Icons.family_restroom_rounded,
                            label: 'Veli / Öğrenci',
                            selected: !isDriver,
                            onTap: () => setState(() {
                              _selectedRole = UserRole.parent;
                              _formError = null;
                            }),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Ana giriş kartı
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (!isDriver) ...[
                            // Kapalı sistem güvenlik bilgi bandı
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color:
                                    AppTheme.primaryBlue.withValues(alpha: 0.07),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.verified_user_outlined,
                                    size: 20,
                                    color: AppTheme.primaryBlue,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      'Yalnızca okul yönetiminin servis sistemine kaydettiği öğrenciler girebilir; atanan servis (${widget.controller.driverProfile.plate}) ve şoför otomatik eşleşir.',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: AppTheme.textPrimary,
                                        height: 1.35,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 14),
                            // Giriş Yap / İlk Giriş Doğrulama seçici
                            Row(
                              children: [
                                Expanded(
                                  child: ChoiceChip(
                                    key: const Key('parent_mode_login'),
                                    label: const SizedBox(
                                      width: double.infinity,
                                      child: Text(
                                        'Giriş Yap',
                                        textAlign: TextAlign.center,
                                      ),
                                    ),
                                    selected: !_isActivationMode,
                                    onSelected: (_) => setState(() {
                                      _isActivationMode = false;
                                      _formError = null;
                                    }),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: ChoiceChip(
                                    key: const Key('parent_mode_activate'),
                                    label: const SizedBox(
                                      width: double.infinity,
                                      child: Text(
                                        'İlk Giriş Doğrula',
                                        textAlign: TextAlign.center,
                                      ),
                                    ),
                                    selected: _isActivationMode,
                                    onSelected: (_) => setState(() {
                                      _isActivationMode = true;
                                      _formError = null;
                                    }),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                          ],

                          if (isDriver) ...[
                            TextField(
                              key: const Key('driver_plate_field'),
                              controller: _driverPlateController,
                              textCapitalization: TextCapitalization.characters,
                              decoration: InputDecoration(
                                labelText: 'Servis Plakası veya Şoför Kodu',
                                hintText: '27 S 1042',
                                prefixIcon:
                                    const Icon(Icons.badge_outlined, size: 20),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                            ),
                            const SizedBox(height: 14),
                            TextField(
                              key: const Key('driver_pin_field'),
                              controller: _driverPinController,
                              obscureText: _obscurePin,
                              keyboardType: TextInputType.number,
                              decoration: InputDecoration(
                                labelText: 'Şifre',
                                prefixIcon:
                                    const Icon(Icons.lock_outline, size: 20),
                                suffixIcon: IconButton(
                                  onPressed: () => setState(
                                    () => _obscurePin = !_obscurePin,
                                  ),
                                  icon: Icon(
                                    _obscurePin
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined,
                                    size: 20,
                                  ),
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                            ),
                            const SizedBox(height: 14),
                            TextField(
                              key: const Key('driver_capacity_field'),
                              controller: _driverCapacityController,
                              keyboardType: TextInputType.number,
                              onChanged: (val) {
                                final parsed = int.tryParse(val.trim());
                                if (parsed != null && parsed >= 4 && parsed <= 55) {
                                  widget.controller.updateBusCapacity(parsed);
                                }
                              },
                              decoration: InputDecoration(
                                labelText: 'Otobüs Kapasitesi (Kaç Kişilik)',
                                hintText: 'Örn: 16',
                                prefixIcon: const Icon(
                                  Icons.event_seat_rounded,
                                  size: 20,
                                ),
                                suffixText: 'kişilik',
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              children: const [14, 16, 19, 27].map((cap) {
                                return ActionChip(
                                  label: Text('$cap kişilik'),
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () {
                                    setState(() {
                                      _driverCapacityController.text = '$cap';
                                    });
                                    widget.controller.updateBusCapacity(cap);
                                  },
                                );
                              }).toList(),
                            ),
                            const SizedBox(height: 12),
                            DropdownButtonFormField<SchoolModel>(
                              key: const Key('driver_school_dropdown'),
                              initialValue: _selectedSchool,
                              isExpanded: true,
                              decoration: InputDecoration(
                                labelText: 'Hedef Okul (Gerçek Okul Rotası)',
                                prefixIcon:
                                    const Icon(Icons.school_rounded, size: 20),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              items: gaziantepRealSchools
                                  .map(
                                    (s) => DropdownMenuItem<SchoolModel>(
                                      value: s,
                                      child: Text(
                                        s.name,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (school) {
                                if (school != null) {
                                  setState(() => _selectedSchool = school);
                                }
                              },
                            ),
                            const SizedBox(height: 12),
                            OutlinedButton.icon(
                              key: const Key('login_manage_students_button'),
                              onPressed: () async {
                                final parsedCap = int.tryParse(
                                  _driverCapacityController.text.trim(),
                                );
                                if (parsedCap != null &&
                                    parsedCap >= 4 &&
                                    parsedCap <= 55) {
                                  widget.controller.updateBusCapacity(parsedCap);
                                }
                                await showDriverStudentSetupSheet(
                                  context,
                                  widget.controller,
                                );
                                if (mounted) setState(() {});
                              },
                              icon: const Icon(Icons.groups_rounded, size: 19),
                              label: Text(
                                'Öğrencileri Gir / Düzenle (${widget.controller.students.length}/${widget.controller.busCapacity} kişi)',
                              ),
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size.fromHeight(44),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                            ),
                          ] else ...[
                            TextField(
                              key: const Key('parent_student_code_field'),
                              controller: _parentIdController,
                              keyboardType: TextInputType.number,
                              decoration: InputDecoration(
                                labelText: _isActivationMode
                                    ? 'Kayıtlı Öğrenci Numarası'
                                    : 'Öğrenci No veya Veli Telefonu',
                                hintText: _isActivationMode
                                    ? 'Örn: 1001'
                                    : 'Örn: 1001 veya 0532 100 10 01',
                                prefixIcon:
                                    const Icon(Icons.school_outlined, size: 20),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                            ),
                            if (_isActivationMode) ...[
                              const SizedBox(height: 12),
                              TextField(
                                key: const Key('parent_phone_field'),
                                controller: _parentPhoneController,
                                keyboardType: TextInputType.phone,
                                decoration: InputDecoration(
                                  labelText: 'Okulda Kayıtlı Veli Telefonu',
                                  hintText: '0532 100 10 01',
                                  prefixIcon: const Icon(
                                    Icons.phone_outlined,
                                    size: 20,
                                  ),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                              ),
                            ],
                            const SizedBox(height: 12),
                            TextField(
                              key: const Key('parent_pin_field'),
                              controller: _parentPinController,
                              obscureText: _obscurePin,
                              keyboardType: TextInputType.number,
                              decoration: InputDecoration(
                                labelText: _isActivationMode
                                    ? 'Yeni Şifre Belirleyin'
                                    : 'Şifre',
                                hintText: 'En az 4 hane',
                                prefixIcon:
                                    const Icon(Icons.lock_outline, size: 20),
                                suffixIcon: IconButton(
                                  onPressed: () => setState(
                                    () => _obscurePin = !_obscurePin,
                                  ),
                                  icon: Icon(
                                    _obscurePin
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined,
                                    size: 20,
                                  ),
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                            ),
                          ],

                          if (_formError != null) ...[
                            const SizedBox(height: 14),
                            Container(
                              key: const Key('login_error_banner'),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFF5F5),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: AppTheme.emergencyRed
                                      .withValues(alpha: 0.4),
                                ),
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
                                      _formError!,
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        color: AppTheme.emergencyRedDark,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],

                          const SizedBox(height: 18),
                          FilledButton(
                            key: const Key('login_submit_button'),
                            onPressed: _submit,
                            child: Text(
                              isDriver
                                  ? 'Şoför Paneline Gir'
                                  : (_isActivationMode
                                      ? 'Kaydı Doğrula ve Giriş Yap'
                                      : 'Veli Paneline Gir'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 18),

                  // Hızlı demo kısayolları (sunum ve test kolaylığı için)
                  const Text(
                    'Hızlı Demo Girişi',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          key: const Key('quick_demo_driver'),
                          onPressed: _quickDemoDriver,
                          icon: const Icon(Icons.directions_bus_rounded, size: 17),
                          label: const Text(
                            'Şoför Demo',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              vertical: 11,
                              horizontal: 8,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          key: const Key('quick_demo_parent'),
                          onPressed: _quickDemoParent,
                          icon: const Icon(Icons.person_outline_rounded, size: 17),
                          label: const Text(
                            'Veli Demo',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              vertical: 11,
                              horizontal: 8,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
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
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: selected ? Colors.white : AppTheme.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
