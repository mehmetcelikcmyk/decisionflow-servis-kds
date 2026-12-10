import 'package:decisionflow_mobile/main.dart';
import 'package:decisionflow_mobile/state/kds_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'Tarihe dayalı yoklama, okul ataması, 2 adımlı animasyonlu Senaryo -> Harita ve Acil Durum akışı',
    (WidgetTester tester) async {
      await tester.pumpWidget(const DecisionFlowApp());
      await tester.pumpAndSettle();

      // 1. Kayıtlı olmayan öğrenci girememeli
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

      // 2. Kayıtlı veli girişi (Ahmet Yılmaz - 1001)
      final quickParent = find.byKey(const Key('quick_demo_parent'));
      await tester.ensureVisible(quickParent);
      await tester.tap(quickParent);
      await tester.pumpAndSettle();

      // Tarih şeridinden Yarın'ı seç ve "Sadece Sabah" gelmeyecek olarak işaretle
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

      // SnackBar'ın alt çipleri kapatmaması için süreyi ilerlet
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      final morningScope = find.byKey(const Key('absence_scope_Sadece Sabah'));
      await tester.ensureVisible(morningScope);
      await tester.tap(morningScope);
      await tester.pumpAndSettle();

      // İletişim sekmesinde Okul Yönetimi Ataması ve Sağlık Kartı görünmeli
      await tester.tap(find.text('İletişim'));
      await tester.pumpAndSettle();
      expect(find.text('Okul Yönetimi Ataması'), findsOneWidget);
      expect(find.byKey(const Key('parent_health_card')), findsOneWidget);

      // Çıkış yap -> Şoför girişi
      await tester.tap(find.byKey(const Key('parent_logout_button')));
      await tester.pumpAndSettle();

      // Şoför girişi artık hazır dolu gelmiyor, plaka ve şifre elle girilir
      await tester.enterText(
        find.byKey(const Key('driver_plate_field')),
        '27 S 1042',
      );
      await tester.enterText(find.byKey(const Key('driver_pin_field')), '1234');
      final driverSubmit = find.byKey(const Key('login_submit_button'));
      await tester.ensureVisible(driverSubmit);
      await tester.tap(driverSubmit);
      await tester.pumpAndSettle();

      // 3. Şoför Yoklama: Yarın seçili olarak velinin bildirimi anında görünmeli
      await tester.tap(find.text('Yoklama'));
      await tester.pumpAndSettle();
      expect(find.text('Gelmeyecek • Sadece Sabah'), findsOneWidget);

      // Bugün'e geçip Bindi ✓ butonunu test et
      final today = DateTime.now();
      await tester
          .tap(find.byKey(Key('date_chip_${KdsController.dateKey(today)}')));
      await tester.pumpAndSettle();
      final boardedBtn = find.byKey(const Key('student_boarded_1'));
      await tester.ensureVisible(boardedBtn);
      await tester.tap(boardedBtn);
      await tester.pumpAndSettle();
      expect(find.text('Bindi ✓'), findsOneWidget);

      // 4. 2 adımlı animasyonlu Senaryo akışı -> Haritada Göster
      await tester.tap(find.text('Senaryo'));
      await tester.pumpAndSettle();

      expect(find.text('Hangi durumu test etmek istiyorsun?'), findsOneWidget);
      final startAnalysis =
          find.byKey(const Key('start_what_if_analysis_button'));
      await tester.ensureVisible(startAnalysis);
      await tester.tap(startAnalysis);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('what_if_comparison_card')), findsOneWidget);
      final showOnMap = find.byKey(const Key('show_scenario_on_map_button'));
      await tester.ensureVisible(showOnMap);
      await tester.tap(showOnMap);
      await tester.pumpAndSettle();

      // Harita sekmesinde senaryo önizleme bandı görünmeli
      expect(find.byKey(const Key('map_scenario_overlay_strip')), findsOneWidget);

      // 5. Acil durum TOPSIS + 112 butonu
      await tester.tap(find.byKey(const Key('appbar_emergency_button')));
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
