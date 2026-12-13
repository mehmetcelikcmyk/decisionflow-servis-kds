import 'package:decisionflow_mobile/main.dart';
import 'package:decisionflow_mobile/state/kds_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<KdsController> _openLogin(WidgetTester tester) async {
  final controller = KdsController();
  addTearDown(controller.dispose);
  await tester.runAsync(() => controller.initialize());
  await tester.pumpWidget(DecisionFlowApp(controller: controller));
  await tester.pumpAndSettle();
  return controller;
}

void main() {
  testWidgets('Şoför girişi yalnızca iki alan ister ve hazır dolu gelmez', (
    tester,
  ) async {
    await _openLogin(tester);

    expect(find.byType(TextField), findsNWidgets(2));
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
    expect(find.text('Öğrenciler'), findsOneWidget);
    expect(find.text('Profil'), findsOneWidget);
  });

  testWidgets('Veli davet kodu GS-2742 ile kayıt olup otomatik servise atanır', (
    tester,
  ) async {
    final controller = await _openLogin(tester);
    await tester.tap(find.byKey(const Key('role_tab_parent')));
    await tester.pumpAndSettle();

    final regBtn = find.byKey(const Key('open_register_screen_button'));
    await tester.ensureVisible(regBtn);
    await tester.tap(regBtn);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('reg_parent_invite_field')),
      'GS-2742',
    );
    await tester.enterText(
      find.byKey(const Key('reg_student_name_field')),
      'Kerem Arslan',
    );
    await tester.enterText(
      find.byKey(const Key('reg_parent_phone_field')),
      '0543 999 88 77',
    );
    await tester.enterText(
      find.byKey(const Key('reg_parent_pin_field')),
      '7788',
    );

    final submitReg = find.byKey(const Key('register_submit_button'));
    await tester.ensureVisible(submitReg);
    await tester.tap(submitReg);
    await tester.pumpAndSettle();

    expect(controller.loggedInStudent?.name, 'Kerem Arslan');
    expect(controller.students.length, 13);
    expect(find.text('Takip'), findsOneWidget);
  });

  testWidgets('Şoför Profil sekmesinden davet kodu görünür ve kapasite değiştirilir', (
    tester,
  ) async {
    await _openLogin(tester);
    final quickDriver = find.byKey(const Key('quick_demo_driver'));
    await tester.ensureVisible(quickDriver);
    await tester.tap(quickDriver);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Profil'));
    await tester.pumpAndSettle();

    expect(find.text('GS-2742'), findsOneWidget);

    final value = find.byKey(const Key('settings_capacity_value'));
    expect(tester.widget<Text>(value).data, '16 kişi');

    final plusBtn = find.byKey(const Key('settings_capacity_plus'));
    await tester.ensureVisible(plusBtn);
    await tester.tap(plusBtn);
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(value).data, '17 kişi');

    final minusBtn = find.byKey(const Key('settings_capacity_minus'));
    for (var i = 0; i < 10; i++) {
      await tester.tap(minusBtn);
      await tester.pumpAndSettle();
    }
    expect(tester.widget<Text>(value).data, '12 kişi');
  });
}
