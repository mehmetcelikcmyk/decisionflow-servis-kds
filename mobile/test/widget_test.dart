import 'package:decisionflow_mobile/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'İki taraflı kapalı sistem giriş, Veli bildirimi -> Şoför senkronizasyonu ve sade KDS akışı',
    (WidgetTester tester) async {
      await tester.pumpWidget(const DecisionFlowApp());
      await tester.pumpAndSettle();

      // 1. Kayıtlı olmayan bir öğrenci Veli girişinden girememeli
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
      expect(find.textContaining('kayıtlı değil'), findsOneWidget);

      // 2. Kayıtlı veli hızlı demo girişi (Ahmet Yılmaz - 1001)
      final quickParent = find.byKey(const Key('quick_demo_parent'));
      await tester.ensureVisible(quickParent);
      await tester.tap(quickParent);
      await tester.pumpAndSettle();

      expect(find.text('Servis Takip'), findsWidgets);
      expect(find.textContaining('Ahmet Yılmaz'), findsOneWidget);

      // Veli "Bugün Gelmeyecek" yapar ve dönüş zamanını "2 Gün Sonra" seçer
      final parentSwitch = find.byKey(const Key('parent_attendance_switch'));
      await tester.ensureVisible(parentSwitch);
      await tester.tap(parentSwitch);
      await tester.pumpAndSettle();

      final returnChip = find.byKey(const Key('return_option_2 Gün Sonra'));
      await tester.ensureVisible(returnChip);
      await tester.tap(returnChip);
      await tester.pumpAndSettle();

      // İletişim sekmesinde şoför ve sağlık/alerji kartını doğrula
      await tester.tap(find.text('İletişim'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('parent_health_card')), findsOneWidget);
      expect(find.text('A Rh+'), findsOneWidget);
      expect(find.text('Mehmet Kaya'), findsOneWidget);
      expect(find.textContaining('0532 410 27 00'), findsOneWidget);

      // Veli panelinden çıkış yap
      await tester.tap(find.byKey(const Key('parent_logout_button')));
      await tester.pumpAndSettle();

      // 3. Şoför girişi yap (varsayılan plaka ve şifre dolu gelir)
      final driverSubmit = find.byKey(const Key('login_submit_button'));
      await tester.ensureVisible(driverSubmit);
      await tester.tap(driverSubmit);
      await tester.pumpAndSettle();

      // Harita sekmesinde "Örnek Veri" ve gereksiz alt butonlar olmamalı
      expect(find.text('Örnek Veri'), findsNothing);
      expect(find.text('Yoklamayı Aç'), findsNothing);
      expect(find.byKey(const Key('one_tap_emergency_button')), findsOneWidget);

      // 4. Yoklama sekmesinde velinin bildirimi ve Bindi butonu görünmeli
      await tester.tap(find.text('Yoklama'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('2 Gün Sonra dönecek'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('student_boarded_2')));
      await tester.pumpAndSettle();
      expect(find.text('Bindi ✓'), findsOneWidget);

      // 5. Acil durum TOPSIS akışı + 112 butonu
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

      // 6. Sadeleştirilmiş Ne Olurdu ekranı
      await tester.tap(find.text('Ne Olurdu'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('what_if_comparison_card')), findsOneWidget);
      expect(find.text('Hızlı Senaryo Seç'), findsOneWidget);
      expect(find.byKey(const Key('slider_duration')), findsOneWidget);

      // 7. Bildirimler sekmesi
      await tester.tap(find.text('Bildirimler'));
      await tester.pumpAndSettle();
      expect(find.textContaining('ACİL DURUM (Bayılma)'), findsOneWidget);
    },
  );
}
