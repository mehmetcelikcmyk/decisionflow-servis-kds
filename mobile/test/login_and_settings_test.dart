import 'package:decisionflow_mobile/main.dart';
import 'package:decisionflow_mobile/state/kds_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _openLogin(WidgetTester tester) async {
  final controller = KdsController();
  await tester.runAsync(() => controller.initialize());
  await tester.pumpWidget(DecisionFlowApp(controller: controller));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Şoför girişi yalnızca plaka ve şifre ister, hazır dolu gelmez', (
    tester,
  ) async {
    await _openLogin(tester);

    expect(find.byType(TextField), findsNWidgets(2));
    expect(find.byKey(const Key('driver_capacity_field')), findsNothing);
    expect(find.byKey(const Key('driver_school_dropdown')), findsNothing);

    final plate = tester.widget<TextField>(
      find.byKey(const Key('driver_plate_field')),
    );
    final pin = tester.widget<TextField>(
      find.byKey(const Key('driver_pin_field')),
    );
    expect(plate.controller!.text, isEmpty);
    expect(pin.controller!.text, isEmpty);
  });

  testWidgets('Yanlış şifre hata gösterir, doğru şifre şoför paneline alır', (
    tester,
  ) async {
    await _openLogin(tester);

    await tester.enterText(
      find.byKey(const Key('driver_plate_field')),
      '27 S 1042',
    );
    await tester.enterText(find.byKey(const Key('driver_pin_field')), '0000');
    await tester.tap(find.byKey(const Key('login_submit_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('login_error_banner')), findsOneWidget);

    await tester.enterText(find.byKey(const Key('driver_pin_field')), '1234');
    await tester.tap(find.byKey(const Key('login_submit_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('login_submit_button')), findsNothing);
    expect(find.text('Yoklama'), findsOneWidget);
  });

  testWidgets('Veli ilk girişte etkinleştirme alanları bağlantıyla açılır', (
    tester,
  ) async {
    await _openLogin(tester);
    await tester.tap(find.byKey(const Key('role_tab_parent')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('parent_phone_field')), findsNothing);
    expect(find.byType(TextField), findsNWidgets(2));

    final toggle = find.byKey(const Key('parent_mode_toggle'));
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('parent_phone_field')), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(3));

    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('parent_phone_field')), findsNothing);
  });

  testWidgets('Servis Ayarları menüsünden kapasite değiştirilebilir', (
    tester,
  ) async {
    await _openLogin(tester);
    final quickDriver = find.byKey(const Key('quick_demo_driver'));
    await tester.ensureVisible(quickDriver);
    await tester.tap(quickDriver);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('driver_more_menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Servis Ayarları'));
    await tester.pumpAndSettle();

    final value = find.byKey(const Key('settings_capacity_value'));
    expect(tester.widget<Text>(value).data, '16 kişi');

    await tester.tap(find.byKey(const Key('settings_capacity_plus')));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(value).data, '17 kişi');

    // Kapasite listedeki öğrenci sayısının (12) altına inemez.
    for (var i = 0; i < 10; i++) {
      await tester.tap(find.byKey(const Key('settings_capacity_minus')));
      await tester.pumpAndSettle();
    }
    expect(tester.widget<Text>(value).data, '12 kişi');
  });
}
