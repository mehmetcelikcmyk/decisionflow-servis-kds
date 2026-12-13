import 'package:flutter/material.dart';

import '../models/kds_models.dart';
import '../state/kds_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/map_stop_picker_sheet.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({
    super.key,
    required this.controller,
    this.initialRole = UserRole.parent,
  });

  final KdsController controller;
  final UserRole initialRole;

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  late UserRole _role;
  bool _submitting = false;
  bool _obscurePin = true;
  String? _error;

  // Sofor kayit alanlari
  final _driverNameCtrl = TextEditingController();
  final _driverPlateCtrl = TextEditingController();
  final _driverPhoneCtrl = TextEditingController();
  final _driverPinCtrl = TextEditingController();
  int _capacity = 16;
  late SchoolModel _selectedSchool;

  // Veli kayit alanlari
  final _inviteCodeCtrl = TextEditingController();
  final _studentNameCtrl = TextEditingController();
  final _parentPhoneCtrl = TextEditingController();
  final _parentPinCtrl = TextEditingController();
  String _bloodType = 'A Rh+';
  String _stopName = gaziantepStopPresets.first.label;
  double _stopLat = gaziantepStopPresets.first.lat;
  double _stopLng = gaziantepStopPresets.first.lng;
  String? _matchedSchoolLabel;

  static const _bloodTypes = [
    'A Rh+',
    'A Rh-',
    'B Rh+',
    'B Rh-',
    'AB Rh+',
    'AB Rh-',
    '0 Rh+',
    '0 Rh-',
  ];

  @override
  void initState() {
    super.initState();
    _role = widget.initialRole;
    _selectedSchool = widget.controller.school;
  }

  @override
  void dispose() {
    _driverNameCtrl.dispose();
    _driverPlateCtrl.dispose();
    _driverPhoneCtrl.dispose();
    _driverPinCtrl.dispose();
    _inviteCodeCtrl.dispose();
    _studentNameCtrl.dispose();
    _parentPhoneCtrl.dispose();
    _parentPinCtrl.dispose();
    super.dispose();
  }

  Future<void> _verifyInviteCode(String value) async {
    final res = await widget.controller.lookupInviteCode(value);
    if (!mounted) return;
    setState(() {
      _matchedSchoolLabel =
          res != null ? '${res.plate} • ${res.schoolName}' : null;
    });
  }

  Future<void> _pickStopOnMap() async {
    final picked = await showMapStopPickerSheet(
      context: context,
      controller: widget.controller,
      initialStopName: _stopName,
      initialLat: _stopLat,
      initialLng: _stopLng,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _stopName = picked.stopName;
      _stopLat = picked.lat;
      _stopLng = picked.lng;
    });
  }

  Future<void> _useDirectGps() async {
    final fix = await widget.controller.readSingleFreshGps();
    if (!mounted) return;
    if (fix == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('GPS sinyali alınamadı.')),
      );
      return;
    }
    setState(() {
      _stopLat = fix.point.lat;
      _stopLng = fix.point.lng;
      _stopName = 'GPS Ev Durağı';
    });
  }

  Future<void> _submit() async {
    setState(() {
      _submitting = true;
      _error = null;
    });

    String? err;
    if (_role == UserRole.driver) {
      err = await widget.controller.registerDriverAccount(
        driverName: _driverNameCtrl.text,
        plate: _driverPlateCtrl.text,
        driverPhone: _driverPhoneCtrl.text,
        pin: _driverPinCtrl.text,
        capacity: _capacity,
        targetSchool: _selectedSchool,
      );
    } else {
      err = await widget.controller.registerParentWithInviteCode(
        inviteCode: _inviteCodeCtrl.text,
        studentName: _studentNameCtrl.text,
        parentName: '',
        parentPhone: _parentPhoneCtrl.text,
        pin: _parentPinCtrl.text,
        stopName: _stopName,
        lat: _stopLat,
        lng: _stopLng,
        bloodType: _bloodType,
      );
    }

    if (!mounted) return;
    setState(() => _submitting = false);
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  InputDecoration _dec(String label, IconData icon, {Widget? suffix}) {
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon, size: 20),
      suffixIcon: suffix,
      isDense: true,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDriver = _role == UserRole.driver;

    return Scaffold(
      backgroundColor: AppTheme.scaffoldBg,
      appBar: AppBar(
        title: const Text('Yeni Hesap'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(18),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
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
                          child: _SegmentBtn(
                            buttonKey: const Key('register_tab_driver'),
                            icon: Icons.directions_bus_filled_rounded,
                            label: 'Şoför Kaydı',
                            selected: isDriver,
                            onTap: () => setState(() {
                              _role = UserRole.driver;
                              _error = null;
                            }),
                          ),
                        ),
                        Expanded(
                          child: _SegmentBtn(
                            buttonKey: const Key('register_tab_parent'),
                            icon: Icons.family_restroom_rounded,
                            label: 'Veli Kaydı',
                            selected: !isDriver,
                            onTap: () => setState(() {
                              _role = UserRole.parent;
                              _error = null;
                            }),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (isDriver) ...[
                            TextField(
                              key: const Key('reg_driver_name_field'),
                              controller: _driverNameCtrl,
                              decoration: _dec('Ad Soyad', Icons.person_outline),
                            ),
                            const SizedBox(height: 12),
                            TextField(
                              key: const Key('reg_driver_plate_field'),
                              controller: _driverPlateCtrl,
                              textCapitalization: TextCapitalization.characters,
                              decoration: _dec(
                                'Servis Plakası',
                                Icons.directions_bus_outlined,
                              ),
                            ),
                            const SizedBox(height: 12),
                            TextField(
                              key: const Key('reg_driver_phone_field'),
                              controller: _driverPhoneCtrl,
                              keyboardType: TextInputType.phone,
                              decoration: _dec('Cep Telefonu', Icons.phone_outlined),
                            ),
                            const SizedBox(height: 12),
                            DropdownButtonFormField<String>(
                              initialValue: _selectedSchool.name,
                              isExpanded: true,
                              decoration: _dec('Hedef Okul', Icons.school_outlined),
                              items: gaziantepRealSchools
                                  .map(
                                    (s) => DropdownMenuItem(
                                      value: s.name,
                                      child: Text(
                                        s.name,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (val) {
                                final match = gaziantepRealSchools.firstWhere(
                                  (s) => s.name == val,
                                  orElse: () => gaziantepRealSchools.first,
                                );
                                setState(() => _selectedSchool = match);
                              },
                            ),
                            const SizedBox(height: 12),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'Koltuk Kapasitesi',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.textPrimary,
                                  ),
                                ),
                                Row(
                                  children: [
                                    IconButton.filledTonal(
                                      onPressed: _capacity > 6
                                          ? () => setState(() => _capacity--)
                                          : null,
                                      icon: const Icon(Icons.remove, size: 18),
                                    ),
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                      ),
                                      child: Text(
                                        '$_capacity',
                                        style: const TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                    IconButton.filledTonal(
                                      onPressed: _capacity < 50
                                          ? () => setState(() => _capacity++)
                                          : null,
                                      icon: const Icon(Icons.add, size: 18),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            TextField(
                              key: const Key('reg_driver_pin_field'),
                              controller: _driverPinCtrl,
                              obscureText: _obscurePin,
                              keyboardType: TextInputType.number,
                              decoration: _dec(
                                'Şifre Belirleyin',
                                Icons.lock_outline,
                                suffix: IconButton(
                                  onPressed: () =>
                                      setState(() => _obscurePin = !_obscurePin),
                                  icon: Icon(
                                    _obscurePin
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined,
                                    size: 20,
                                  ),
                                ),
                              ),
                            ),
                          ] else ...[
                            TextField(
                              key: const Key('reg_parent_invite_field'),
                              controller: _inviteCodeCtrl,
                              textCapitalization: TextCapitalization.characters,
                              onChanged: _verifyInviteCode,
                              decoration: InputDecoration(
                                labelText: 'Servis Davet Kodu',
                                hintText: 'GS-2742',
                                prefixIcon: const Icon(
                                  Icons.vpn_key_outlined,
                                  size: 20,
                                ),
                                isDense: true,
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                            ),
                            if (_matchedSchoolLabel != null) ...[
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 7,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFECFDF5),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: const Color(0xFFA7F3D0),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.verified_rounded,
                                      size: 17,
                                      color: AppTheme.savingsGreen,
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        _matchedSchoolLabel!,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: Color(0xFF065F46),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    key: const Key('reg_student_name_field'),
                                    controller: _studentNameCtrl,
                                    decoration: _dec(
                                      'Öğrenci Adı Soyadı',
                                      Icons.person_outline,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                SizedBox(
                                  width: 132,
                                  child: DropdownButtonFormField<String>(
                                    initialValue: _bloodType,
                                    isExpanded: true,
                                    decoration: InputDecoration(
                                      labelText: 'Kan Grubu',
                                      isDense: true,
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 11,
                                      ),
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                    ),
                                    items: _bloodTypes
                                        .map(
                                          (b) => DropdownMenuItem(
                                            value: b,
                                            child: Text(
                                              b,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        )
                                        .toList(),
                                    onChanged: (v) {
                                      if (v != null) {
                                        setState(() => _bloodType = v);
                                      }
                                    },
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            TextField(
                              key: const Key('reg_parent_phone_field'),
                              controller: _parentPhoneCtrl,
                              keyboardType: TextInputType.phone,
                              decoration: _dec(
                                'Veli Cep Telefonu',
                                Icons.phone_outlined,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF8FAFC),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: AppTheme.cardBorder),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      const Icon(
                                        Icons.home_work_outlined,
                                        size: 18,
                                        color: AppTheme.primaryBlue,
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          _stopName,
                                          style: const TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w800,
                                            color: AppTheme.textPrimary,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    '${_stopLat.toStringAsFixed(4)}, ${_stopLng.toStringAsFixed(4)}',
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      color: AppTheme.textSecondary,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: OutlinedButton.icon(
                                          key: const Key(
                                            'reg_pick_stop_map_button',
                                          ),
                                          onPressed: _pickStopOnMap,
                                          icon: const Icon(
                                            Icons.map_outlined,
                                            size: 17,
                                          ),
                                          label: const Text('Haritadan Seç'),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      OutlinedButton.icon(
                                        key: const Key(
                                          'reg_pick_stop_gps_button',
                                        ),
                                        onPressed: _useDirectGps,
                                        icon: const Icon(
                                          Icons.my_location_rounded,
                                          size: 17,
                                        ),
                                        label: const Text('GPS'),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
                            TextField(
                              key: const Key('reg_parent_pin_field'),
                              controller: _parentPinCtrl,
                              obscureText: _obscurePin,
                              keyboardType: TextInputType.number,
                              decoration: _dec(
                                'Şifre Belirleyin',
                                Icons.lock_outline,
                                suffix: IconButton(
                                  onPressed: () =>
                                      setState(() => _obscurePin = !_obscurePin),
                                  icon: Icon(
                                    _obscurePin
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined,
                                    size: 20,
                                  ),
                                ),
                              ),
                            ),
                          ],
                          if (_error != null) ...[
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.all(11),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFF5F5),
                                borderRadius: BorderRadius.circular(11),
                                border: Border.all(
                                  color: AppTheme.emergencyRed.withValues(
                                    alpha: 0.4,
                                  ),
                                ),
                              ),
                              child: Text(
                                _error!,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.emergencyRedDark,
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(height: 16),
                          FilledButton(
                            key: const Key('register_submit_button'),
                            onPressed: _submitting ? null : _submit,
                            child: Text(
                              _submitting
                                  ? 'Kaydediliyor'
                                  : 'Kaydı Tamamla',
                            ),
                          ),
                        ],
                      ),
                    ),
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

class _SegmentBtn extends StatelessWidget {
  const _SegmentBtn({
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
          padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 8),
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
                  fontSize: 13.5,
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
