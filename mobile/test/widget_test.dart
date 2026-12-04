import 'package:decisionflow_mobile/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'DecisionFlow KDS temel akışı: Yoklama, Acil Durum TOPSIS, Ne Olurdu ve Bildirimler',
    (WidgetTester tester) async {
      await tester.pumpWidget(const DecisionFlowApp());
      await tester.pumpAndSettle();

      // 1. Harita sekmesi ve üstteki Tek Tuş Acil Durum butonu görünür olmalı
      expect(find.byKey(const Key('one_tap_emergency_button')), findsOneWidget);
      expect(find.text('Harita'), findsOneWidget);
      expect(find.text('Yoklama'), findsOneWidget);
      expect(find.text('Ne Olurdu'), findsOneWidget);
      expect(find.text('Bildirimler'), findsOneWidget);

      // 2. Yoklama sekmesine geç, öğrenciyi gelmeyecek işaretle ve rotayı güncelle
      await tester.tap(find.text('Yoklama'));
      await tester.pumpAndSettle();

      expect(find.text('Ahmet Yılmaz'), findsOneWidget);
      await tester.tap(find.byKey(const Key('student_switch_1')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('update_route_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('savings_banner')), findsOneWidget);
      expect(find.textContaining('gelmeyen öğrenci rotadan çıkarıldı'), findsWidgets);

      // 3. Tek Tuş Acil Durum ekranını aç, Bayılma vakasını seç ve TOPSIS önerilerini doğrula
      await tester.tap(find.byKey(const Key('appbar_emergency_button')));
      await tester.pumpAndSettle();

      expect(find.text('Acil Durum Hastane Önerisi'), findsOneWidget);
      await tester.tap(find.byKey(const Key('emergency_case_bayilma')));
      await tester.pumpAndSettle();

      expect(find.text('#1 EN UYGUN ÖNERİ'), findsOneWidget);
      expect(find.textContaining('TOPSIS:'), findsNWidgets(3));

      // İlk önerilen hastaneyi seç -> Harita sekmesine acil rota tetiklenmeli
      final startRouteBtn = find.text('Haritada Acil Rotayı Başlat');
      await tester.ensureVisible(startRouteBtn);
      await tester.tap(startRouteBtn);
      await tester.pumpAndSettle();

      expect(find.textContaining('Acil Yönlendirme Aktif'), findsOneWidget);

      // 4. Ne Olurdu sekmesini aç ve kıyaslama kartını doğrula
      await tester.tap(find.text('Ne Olurdu'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('slider_duration')), findsOneWidget);
      expect(find.byKey(const Key('slider_distance')), findsOneWidget);
      expect(find.byKey(const Key('slider_occupancy')), findsOneWidget);
      expect(find.byKey(const Key('what_if_comparison_card')), findsOneWidget);
      expect(find.text('Eski Rota vs Yeni Rota Kıyaslaması'), findsOneWidget);

      // 5. Bildirim Geçmişi sekmesini aç ve otomatik acil durum bildirimini doğrula
      await tester.tap(find.text('Bildirimler'));
      await tester.pumpAndSettle();

      expect(find.textContaining('ACİL DURUM (Bayılma)'), findsOneWidget);
    },
  );
}
