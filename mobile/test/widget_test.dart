import 'package:decisionflow_mobile/main.dart';
import 'package:decisionflow_mobile/services/phone_dialer_service.dart';
import 'package:decisionflow_mobile/state/kds_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('PhoneDialerService telefon numaralarini temizler', () {
    expect(PhoneDialerService.sanitizePhone('112'), '112');
    expect(PhoneDialerService.sanitizePhone('0532 410 27 00'), '05324102700');
    expect(PhoneDialerService.sanitizePhone('+90 (532) 410-27-00'), '+905324102700');
  });

  testWidgets(
    'Giris, Veli Gercek Haritali Takip, Profil Saglik, Sofor Ogrenciler, Karar Merkezi ve TOPSIS Acil akisi',
    (WidgetTester tester) async {
      await tester.pumpWidget(const DecisionFlowApp());
      await tester.pumpAndSettle();

      // 1. Kayitli olmayan ogrenci girememeli
      await tester.tap(find.byKey(const Key('role_tab_parent')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('parent_student_code_field')),
        '9999',
      );
      await tester.enterText(
        find.byKey(const Key('parent_pin_field')),
        '1234',
      );
      final submitBtn = find.byKey(const Key('login_submit_button'));
      await tester.ensureVisible(submitBtn);
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('login_error_banner')), findsOneWidget);

      // 2. Kayitli veli girisi -> Tam ekran gercek FlutterMap haritasi gorunmeli
      final quickParent = find.byKey(const Key('quick_demo_parent'));
      await tester.ensureVisible(quickParent);
      await tester.tap(quickParent);
      await tester.pumpAndSettle();

      expect(find.byType(FlutterMap), findsOneWidget);
      expect(find.byKey(const Key('parent_top_call_driver_button')), findsOneWidget);

      // Tarih seridinden Yarin secilip Sadece Sabah izinli isaretlenmeli
      final tomorrow = DateTime.now().add(const Duration(days: 1));
      final tomorrowChip =
          find.byKey(Key('date_chip_${KdsController.dateKey(tomorrow)}'));
      await tester.ensureVisible(tomorrowChip);
      await tester.tap(tomorrowChip);
      await tester.pumpAndSettle();

      final parentSwitch = find.byKey(const Key('parent_attendance_switch'));
      await tester.ensureVisible(parentSwitch);
      await tester.tap(parentSwitch);
      await tester.pumpAndSettle();

      final morningScope = find.byKey(const Key('absence_scope_Sadece Sabah'));
      await tester.ensureVisible(morningScope);
      await tester.tap(morningScope);
      await tester.pumpAndSettle();

      // Veli Profil sekmesinde Saglik Karti ve Ev Duragi Guncelle gorunmeli
      await tester.tap(find.text('Profil'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('parent_health_card')), findsOneWidget);
      expect(find.byKey(const Key('parent_update_stop_button')), findsOneWidget);

      // Cikis yap -> Sofor girisi
      final parentLogout = find.byKey(const Key('parent_logout_button'));
      await tester.ensureVisible(parentLogout);
      await tester.tap(parentLogout);
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('driver_plate_field')),
        '27 S 1042',
      );
      await tester.enterText(find.byKey(const Key('driver_pin_field')), '1234');
      final driverSubmit = find.byKey(const Key('login_submit_button'));
      await tester.ensureVisible(driverSubmit);
      await tester.tap(driverSubmit);
      await tester.pumpAndSettle();

      // 3. Sofor Ogrenciler sekmesinde velinin Yarin bildirimi gorunmeli
      await tester.tap(find.text('Öğrenciler'));
      await tester.pumpAndSettle();
      expect(find.text('Gelmeyecek • Sadece Sabah'), findsOneWidget);

      // Bugun'e gecip Bindi butonunu test et
      final today = DateTime.now();
      await tester
          .tap(find.byKey(Key('date_chip_${KdsController.dateKey(today)}')));
      await tester.pumpAndSettle();
      final boardedBtn = find.byKey(const Key('student_boarded_1'));
      await tester.ensureVisible(boardedBtn);
      await tester.tap(boardedBtn);
      await tester.pumpAndSettle();
      expect(find.text('Serviste'), findsOneWidget);

      // 4. Karar Merkezi gercek harita onizlemesi -> Haritada Onizle
      await tester.tap(find.text('Karar'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('what_if_comparison_card')), findsOneWidget);
      final showOnMap = find.byKey(const Key('show_scenario_on_map_button'));
      await tester.ensureVisible(showOnMap);
      await tester.tap(showOnMap);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('map_scenario_overlay_strip')), findsOneWidget);

      // 5. Harita ustundeki tek kirmizi ACIL butonu -> TOPSIS + 112 Ara
      await tester.tap(find.byKey(const Key('one_tap_emergency_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('call_112_button')), findsOneWidget);
      await tester.tap(find.byKey(const Key('emergency_case_bayilma')));
      await tester.pumpAndSettle();
      expect(find.text('#1 EN UYGUN ÖNERİ'), findsOneWidget);

      final startRouteBtn = find.text('Haritada Acil Rotayı Başlat');
      await tester.ensureVisible(startRouteBtn);
      await tester.tap(startRouteBtn);
      await tester.pumpAndSettle();
      expect(find.textContaining('Acil Yönlendirme Aktif'), findsOneWidget);
    },
  );
}
