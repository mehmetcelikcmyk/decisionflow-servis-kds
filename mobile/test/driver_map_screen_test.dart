import 'dart:typed_data';

import 'package:decisionflow_mobile/models/kds_models.dart';
import 'package:decisionflow_mobile/screens/driver_map_screen.dart';
import 'package:decisionflow_mobile/services/kds_api_service.dart';
import 'package:decisionflow_mobile/state/kds_controller.dart';
import 'package:decisionflow_mobile/theme/app_theme.dart';
import 'package:decisionflow_mobile/widgets/service_map_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

/// Testlerde ağ isteği atmadan 1x1 şeffaf PNG döndüren TileProvider.
class _FakeTileProvider extends TileProvider {
  static final Uint8List _transparentPng = Uint8List.fromList(<int>[
    0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
    0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
    0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
    0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
    0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
    0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
    0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
    0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
    0x42, 0x60, 0x82,
  ]);

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    return MemoryImage(Uint8List.fromList(_transparentPng));
  }
}

void main() {
  Future<KdsController> createInitializedController(WidgetTester tester) async {
    final controller = KdsController(
      apiService: KdsApiService(useLiveBackend: false),
    );
    addTearDown(controller.dispose);
    await tester.runAsync(controller.initialize);
    controller.loginAsDriver(plateOrCode: '27 S 1042', pin: '1234');
    return controller;
  }

  testWidgets(
    'Harita katman sırası (TileLayer -> PolylineLayer -> MarkerLayer), pinler ve bilgi balonu',
    (WidgetTester tester) async {
      final controller = await createInitializedController(tester);
      var emergencyOpened = false;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: ListenableBuilder(
              listenable: controller,
              builder: (_, _) => DriverMapScreen(
                controller: controller,
                onOpenEmergency: () => emergencyOpened = true,
                tileProvider: _FakeTileProvider(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. FlutterMap ve katman sırası doğrulaması
      final flutterMap =
          tester.widget<FlutterMap>(find.byKey(const Key('decisionflow_flutter_map')));
      expect(flutterMap.children.length, 3);
      expect(flutterMap.children[0], isA<TileLayer>());
      expect(flutterMap.children[1], isA<PolylineLayer>());
      expect(flutterMap.children[2], isA<MarkerLayer>());

      // Gaziantep merkez koordinatı
      expect(flutterMap.options.initialCenter.latitude, closeTo(37.07, 0.02));
      expect(flutterMap.options.initialCenter.longitude, closeTo(37.35, 0.04));

      // 2. Temel işaretçiler görünmeli (servis, okul, öğrenciler, hastaneler)
      expect(find.byKey(const Key('marker_bus')), findsOneWidget);
      expect(find.byKey(const Key('marker_school')), findsOneWidget);
      expect(find.byKey(const Key('marker_student_1')), findsOneWidget);
      expect(find.byKey(const Key('marker_hospital_5')), findsOneWidget);

      // 3. Alt şoför özet kartı sıradaki durağı ve acil butonunu göstermeli
      expect(find.byKey(const Key('driver_bottom_summary_card')), findsOneWidget);
      expect(find.textContaining('İbrahimli'), findsOneWidget);

      // Tek tuş acil durum bağlantısı çalışmalı
      await tester.tap(find.byKey(const Key('one_tap_emergency_button')));
      await tester.pumpAndSettle();
      expect(emergencyOpened, isTrue);

      // 4. Öğrenci durağı pinine dokununca bilgi balonu açılmalı
      await tester.tap(find.byKey(const Key('marker_student_1')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('map_info_bubble')), findsOneWidget);
      expect(find.text('Ahmet Yılmaz'), findsOneWidget);

      // Bilgi balonundan tek dokunuşla "Servise Bindi ✓" işaretlenebilmeli
      await tester.tap(find.byKey(const Key('map_info_bubble_primary_action')));
      await tester.pumpAndSettle();
      expect(controller.boardedStudentIdSet.contains(1), isTrue);

      // Bilgi balonunu kapatıp hastane pinine dokununca yoğunluk & acil yönlendirme görünmeli
      await tester.tap(find.byKey(const Key('map_info_bubble_close')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('marker_hospital_5')));
      await tester.pumpAndSettle();
      expect(find.text('Özel SANKO Üniversitesi Hastanesi'), findsOneWidget);

      await tester.tap(find.byKey(const Key('map_info_bubble_primary_action')));
      await tester.pumpAndSettle();

      // Acil rota kırmızı + eski rota kesikli gri çizilmeli
      expect(controller.isEmergencyModeActive, isTrue);
      final emergencyPolylineLayer =
          tester.widget<PolylineLayer>(find.byType(PolylineLayer));
      expect(emergencyPolylineLayer.polylines.length, 2);
      expect(emergencyPolylineLayer.polylines[0].color, AppTheme.oldRouteGrey);
      expect(emergencyPolylineLayer.polylines[1].color, AppTheme.emergencyRed);
    },
  );

  testWidgets(
    'Harita üzerinden yol engeli ekleme, eski/yeni rota çizimi ve engel kaldırma akışı',
    (WidgetTester tester) async {
      final controller = await createInitializedController(tester);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: ListenableBuilder(
              listenable: controller,
              builder: (_, _) => DriverMapScreen(
                controller: controller,
                onOpenEmergency: () {},
                tileProvider: _FakeTileProvider(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Engel ekleme modunu aç
      await tester.tap(find.byKey(const Key('map_toggle_obstacle_mode_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('obstacle_mode_banner')), findsOneWidget);

      // Haritanın ortasına dokun -> Engel seçim BottomSheet açılmalı
      await tester.tap(find.byKey(const Key('decisionflow_flutter_map')));
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('obstacle_type_road_closed')), findsOneWidget);
      expect(find.byKey(const Key('obstacle_type_heavy_traffic')), findsOneWidget);

      // "Yoğun Trafik" seçip yeni rota hesaplat
      await tester.tap(find.byKey(const Key('obstacle_type_heavy_traffic')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_add_obstacle_button')));
      await tester.pumpAndSettle();

      // Engel eklendi, eski rota kesikli gri + yeni rota canlı mavi çizilmeli
      expect(controller.blockedPoints.length, 1);
      expect(controller.previousRoute, isNotNull);
      expect(find.byKey(const Key('marker_obstacle_0')), findsOneWidget);

      final polylineLayer =
          tester.widget<PolylineLayer>(find.byType(PolylineLayer));
      expect(polylineLayer.polylines.length, 2);
      expect(polylineLayer.polylines[0].color, AppTheme.oldRouteGrey);
      expect(polylineLayer.polylines[1].color, AppTheme.primaryBlue);

      // Engel pinine dokunup kaldır
      await tester.tap(find.byKey(const Key('marker_obstacle_0')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('map_info_bubble')), findsOneWidget);

      await tester.tap(find.byKey(const Key('map_info_bubble_primary_action')));
      await tester.pumpAndSettle();
      expect(controller.blockedPoints, isEmpty);
    },
  );

  testWidgets(
    'ServiceMapView dışarıdan verilen ham veriyle bağımsız bileşen olarak çalışır',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ServiceMapView(
              busLocation: const GeoPointModel(lat: 37.0812, lng: 37.3185),
              driverPlate: '27 S 1042',
              school: const SchoolModel(
                name: 'Gaziantep Anadolu Lisesi',
                address: 'Güvenevler Mah., Şehitkamil',
                lat: 37.088579,
                lng: 37.347790,
              ),
              students: const [
                StudentModel(
                  id: 1,
                  name: 'Ahmet Yılmaz',
                  stopName: 'İbrahimli',
                  lat: 37.0785,
                  lng: 37.3264,
                  attending: true,
                ),
                StudentModel(
                  id: 2,
                  name: 'Elif Çelik',
                  stopName: 'Atatürk Parkı',
                  lat: 37.0684,
                  lng: 37.3389,
                  attending: false,
                ),
              ],
              orderedStopIds: const [1],
              skippedStudentIds: const {2},
              boardedStudentIds: const {},
              hospitals: const [
                HospitalModel(
                  id: 5,
                  name: 'Özel SANKO Hastanesi',
                  district: 'Şehitkamil',
                  lat: 37.0679,
                  lng: 37.3672,
                  pediatricErScore: 9,
                  traumaScore: 8,
                  allergyScore: 9,
                  feverScore: 9,
                  occupancyPercent: 35,
                ),
              ],
              activePolyline: const [
                [37.0812, 37.3185],
                [37.0785, 37.3264],
                [37.088579, 37.347790],
              ],
              previousPolyline: const [
                [37.0812, 37.3185],
                [37.0684, 37.3389],
                [37.088579, 37.347790],
              ],
              tileProvider: _FakeTileProvider(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('decisionflow_flutter_map')), findsOneWidget);
      expect(find.byKey(const Key('marker_bus')), findsOneWidget);
      expect(find.byKey(const Key('marker_student_1')), findsOneWidget);
      expect(find.byKey(const Key('marker_student_2')), findsOneWidget);
      expect(find.byKey(const Key('marker_hospital_5')), findsOneWidget);
      expect(find.byKey(const Key('marker_school')), findsOneWidget);
    },
  );

  testWidgets(
    'Sefere Başla akışı, öğrencilere kaç durak sonra ve tahmini geliş bildirimi',
    (WidgetTester tester) async {
      final controller = await createInitializedController(tester);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: ListenableBuilder(
              listenable: controller,
              builder: (_, _) => DriverMapScreen(
                controller: controller,
                onOpenEmergency: () {},
                tileProvider: _FakeTileProvider(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Başlangıçta sefer aktif olmamalı ve "Sefere Başla" görünmeli
      expect(controller.isTripStarted, isFalse);
      expect(find.byKey(const Key('start_trip_button')), findsOneWidget);

      // Şoför "Sefere Başla" butonuna basar
      await tester.tap(find.byKey(const Key('start_trip_button')));
      await tester.pumpAndSettle();

      expect(controller.isTripStarted, isTrue);
      // Tüm aktif öğrencilere "sefer_bildirimi" kategorisinde bildirim gitmeli
      final tripNotifs = controller.notifications
          .where((n) => n.category == 'sefer_bildirimi')
          .toList();
      expect(tripNotifs.length, greaterThanOrEqualTo(controller.attendingCount));

      // 1. ve 3. öğrencilerin kaç durak sonra + tahmini süre değerleri dolu olmalı
      final firstId = controller.pendingStudentsInOrder.first.id;
      final thirdId = controller.pendingStudentsInOrder[2].id;
      expect(controller.getStopsAwayForStudent(firstId), 1);
      expect(controller.getStopsAwayForStudent(thirdId), 3);
      expect(controller.getEtaMinutesForStudent(firstId), greaterThan(0));
      expect(
        controller.getEtaMinutesForStudent(thirdId),
        greaterThan(controller.getEtaMinutesForStudent(firstId)),
      );

      // SnackBar kapandıktan sonra Durak Varışları penceresi açılabilmeli
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('show_student_eta_list_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('student_eta_sheet_list')), findsOneWidget);
      expect(find.text('Bildirildi'), findsOneWidget);
    },
  );

  testWidgets(
    'Servis durakları geçtikçe geçilen yol Google Maps gibi soluklaşır, kalan yol canlı kalır',
    (WidgetTester tester) async {
      final controller = await createInitializedController(tester);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: ListenableBuilder(
              listenable: controller,
              builder: (_, _) => DriverMapScreen(
                controller: controller,
                onOpenEmergency: () {},
                tileProvider: _FakeTileProvider(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Başlangıçta tüm rota tek parça canlı mavi olmalı
      final initialLayer =
          tester.widget<PolylineLayer>(find.byType(PolylineLayer));
      expect(initialLayer.polylines.length, 1);
      expect(initialLayer.polylines.first.color, AppTheme.primaryBlue);

      // Sefere başla ve ilk öğrenciyi Bindi ✓ işaretle -> araç ilerler
      await tester.tap(find.byKey(const Key('start_trip_button')));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('board_next_student_button')));
      await tester.pumpAndSettle();

      // Geçilen kısım soluk renkli, kalan kısım canlı mavi olmalı
      final afterPassLayer =
          tester.widget<PolylineLayer>(find.byType(PolylineLayer));
      expect(afterPassLayer.polylines.length, 2);
      expect(
        afterPassLayer.polylines[0].color,
        AppTheme.passedRouteFaded.withValues(alpha: 0.72),
      );
      expect(afterPassLayer.polylines[1].color, AppTheme.primaryBlue);
      expect(find.textContaining('Geçilen Yol'), findsOneWidget);
    },
  );

  testWidgets(
    'Şoför kapasite ve gerçek okul seçimi, öğrenci ekle/çıkar ve tüm öğrenciler gelmeyince sefer iptali',
    (WidgetTester tester) async {
      final controller = KdsController(
        apiService: KdsApiService(useLiveBackend: false),
      );
      addTearDown(controller.dispose);
      await tester.runAsync(controller.initialize);

      // Başlangıç okul koordinatı Antep Kalesi değil Gaziantep Anadolu Lisesi olmalı
      expect(controller.school.name, 'Gaziantep Anadolu Lisesi');
      expect(controller.school.lat, closeTo(37.088579, 0.001));
      expect(controller.school.lng, closeTo(37.347790, 0.001));

      // 1. Şoför girişinde 13 kişilik otobüs ve Gaziantep TOBB Fen Lisesi seçimi
      final targetSchool = gaziantepRealSchools[1]; // Gaziantep TOBB Fen Lisesi
      final loginErr = controller.loginAsDriver(
        plateOrCode: '27 S 1042',
        pin: '1234',
        capacity: 13,
        targetSchool: targetSchool,
      );
      expect(loginErr, isNull);
      expect(controller.busCapacity, 13);
      expect(controller.school.name, 'Gaziantep TOBB Fen Lisesi');
      expect(controller.school.lat, closeTo(37.018265, 0.001));
      expect(controller.school.lng, closeTo(37.388748, 0.001));

      // 2. Yeni öğrenci ekleme (veli adı, veli tel, öğrenci no ile 12 -> 13)
      final addOk = await tester.runAsync(
        () => controller.addStudent(
          name: 'Emirhan Kaya',
          stopName: 'Binevler Meydanı',
          lat: 37.0472,
          lng: 37.3395,
          parentName: 'Ayşe Kaya',
          parentPhone: '0532 555 44 33',
          studentCode: '2045',
        ),
      );
      expect(addOk, isNull);
      expect(controller.students.length, 13);
      expect(controller.students.last.parentName, 'Ayşe Kaya');
      expect(controller.students.last.parentPhone, '0532 555 44 33');
      expect(controller.students.last.studentCode, '2045');

      final capacityFullErr = await tester.runAsync(
        () => controller.addStudent(
          name: 'Fazla Öğrenci',
          stopName: 'Karataş',
          lat: 37.0245,
          lng: 37.3418,
        ),
      );
      expect(capacityFullErr, isNotNull);
      expect(capacityFullErr, contains('kapasitesi dolu'));

      // 3. Öğrenci çıkarıldığında rota daha kısa olmalı
      final distBeforeRemove = controller.activeRoute!.totalDistanceKm;
      final addedId = controller.students.last.id;
      await tester.runAsync(() => controller.removeStudent(addedId));
      expect(controller.students.length, 12);
      expect(controller.activeRoute!.totalDistanceKm, lessThan(distBeforeRemove));

      // 4. Tüm öğrenciler gelmeyecek işaretlendiğinde sefer iptal olmalı
      for (final s in List<StudentModel>.from(controller.students)) {
        await tester.runAsync(
          () => controller.toggleStudentAttendance(s.id, false),
        );
      }
      await tester.runAsync(controller.applyAttendanceAndOptimizeRoute);
      expect(controller.isTripCancelled, isTrue);
      expect(controller.activeRoute, isNull);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: ListenableBuilder(
              listenable: controller,
              builder: (_, _) => DriverMapScreen(
                controller: controller,
                onOpenEmergency: () {},
                tileProvider: _FakeTileProvider(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('trip_cancelled_card_banner')), findsOneWidget);
      final cancelledLayer =
          tester.widget<PolylineLayer>(find.byType(PolylineLayer));
      expect(cancelledLayer.polylines, isEmpty);

      // 5. Tek öğrenci tekrar aktif yapıldığında otobüs konumu bozulmadan kısa rota oluşmalı
      final startLat = controller.busLocation.lat;
      final startLng = controller.busLocation.lng;
      await tester.runAsync(
        () => controller.toggleStudentAttendance(controller.students.first.id, true),
      );
      await tester.runAsync(controller.applyAttendanceAndOptimizeRoute);
      await tester.pumpAndSettle();

      expect(controller.isTripCancelled, isFalse);
      expect(controller.activeRoute, isNotNull);
      expect(controller.busLocation.lat, closeTo(startLat, 1e-6));
      expect(controller.busLocation.lng, closeTo(startLng, 1e-6));
      expect(controller.activeRoute!.orderedStopIds.length, 1);
    },
  );

  testWidgets(
    'Canlı GPS yakınlığına göre en yakın öğrenci öne gelir, 220m dışında Alındı kilitlenir ve yaklaşınca açılır',
    (WidgetTester tester) async {
      final controller = await createInitializedController(tester);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: ListenableBuilder(
              listenable: controller,
              builder: (_, _) => DriverMapScreen(
                controller: controller,
                onOpenEmergency: () {},
                tileProvider: _FakeTileProvider(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Seferi başlat
      await tester.tap(find.byKey(const Key('start_trip_button')));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 3));

      // 1. Telefon tüm duraklara ~900 metre uzaktayken Alındı kilitli olmalı
      controller.simulateLiveGpsPositionForTest(lat: 37.0860, lng: 37.3190);
      await tester.pumpAndSettle();
      expect(controller.isBoardingUnlockedByProximity, isFalse);

      final farTargetId = controller.nextPendingStudent!.id;
      await tester.tap(find.byKey(const Key('board_next_student_button')));
      await tester.pumpAndSettle();
      // Yanlışlıkla tek dokunuş öğrenciyi bindirmemeli
      expect(controller.boardedStudentIdSet.contains(farTargetId), isFalse);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();

      // 2. Telefon Merve Şahin durağının (37.0695, 37.3586) 40 metre yakınına geldiğinde
      //    Merve Şahin otomatik ekrana gelmeli ve tek dokunuşla Alındı aktif olmalı
      controller.simulateLiveGpsPositionForTest(lat: 37.0697, lng: 37.3585);
      await tester.pumpAndSettle();
      expect(controller.nextPendingStudent?.name, 'Merve Şahin');
      expect(controller.isBoardingUnlockedByProximity, isTrue);

      await tester.tap(find.byKey(const Key('board_next_student_button')));
      await tester.pumpAndSettle();
      expect(controller.boardedStudentIdSet.contains(6), isTrue);

      // 3. Yakıt tasarrufu optimizasyon hedefini rotaya uygulama
      controller.updateWhatIfParameters(
        optimizationGoal: 'fuel',
        roadCondition: 'normal',
      );
      await tester.runAsync(controller.applyWhatIfToRoute);
      expect(controller.activeOptimizationGoal, 'fuel');
      expect(controller.activeOptimizationGoalLabel, 'Yakıt Tasarrufu');
    },
  );

  testWidgets(
    'Sefer öncesi ana haritada 3 KDS aday rotası (En Hızlı, En Kısa, Ekonomik) görünür ve şoför seçtiği rotayla başlar',
    (WidgetTester tester) async {
      final controller = await createInitializedController(tester);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: ListenableBuilder(
              listenable: controller,
              builder: (_, _) => DriverMapScreen(
                controller: controller,
                onOpenEmergency: () {},
                tileProvider: _FakeTileProvider(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Sefer başlamadan önce 3 KDS alternatif rota kartı ve katman çubuğu görünmeli
      expect(controller.routeCandidates.length, 3);
      expect(find.byKey(const Key('kds_map_layer_legend_bar')), findsOneWidget);
      expect(find.byKey(const Key('kds_route_candidate_fastest')), findsOneWidget);
      expect(find.byKey(const Key('kds_route_candidate_shortest')), findsOneWidget);
      expect(find.byKey(const Key('kds_route_candidate_eco')), findsOneWidget);
      expect(find.text('ÖNERİ'), findsOneWidget);

      // 2. Şoför "En Kısa" aday rotayı seçtiğinde üst katman ve başlatma butonu güncellenmeli
      await tester.tap(find.byKey(const Key('kds_route_candidate_shortest')));
      await tester.pumpAndSettle();
      expect(controller.selectedRouteCandidateId, 'shortest');
      expect(controller.activeOptimizationGoal, 'distance');
      expect(find.text('En Kısa Rotayla Başla'), findsOneWidget);

      // 3. Seçili rotayla sefere başlandığında karar kartları kapanıp sürüş modu başlamalı
      await tester.tap(find.byKey(const Key('start_trip_button')));
      await tester.pumpAndSettle();
      expect(controller.isTripStarted, isTrue);
      expect(controller.isInAppNavigationActive, isTrue);
      expect(find.byKey(const Key('kds_route_candidate_shortest')), findsNothing);
      // Rota çizgisi üzerinde gidiş yönü oku görünmeli
      expect(find.byKey(const Key('route_direction_arrow_0')), findsOneWidget);
    },
  );

  test(
    'Rota gidiş yönü okları (sampleRouteDirectionArrows) pusula açılarını doğru hesaplar ve pin çakışmasını önler',
    () {
      const center = LatLng(37.0700, 37.3500);
      // Kuzey (0°), Doğu (90°), Güney (180°), Batı (270°) doğrulaması
      expect(
        ServiceMapView.bearingDegrees(center, const LatLng(37.0720, 37.3500)),
        closeTo(0.0, 0.5),
      );
      expect(
        ServiceMapView.bearingDegrees(center, const LatLng(37.0700, 37.3525)),
        closeTo(90.0, 0.5),
      );
      expect(
        ServiceMapView.bearingDegrees(center, const LatLng(37.0680, 37.3500)),
        closeTo(180.0, 0.5),
      );
      expect(
        ServiceMapView.bearingDegrees(center, const LatLng(37.0700, 37.3475)),
        closeTo(270.0, 0.5),
      );

      // ~330 metrelik doğu yönlü cadde üzerinde 80m aralıkla yön okları üretilmeli
      const street = <LatLng>[
        LatLng(37.0700, 37.3500),
        LatLng(37.0700, 37.3538),
      ];
      final samples = ServiceMapView.sampleRouteDirectionArrows(
        street,
        initialOffsetMeters: 40.0,
        nearSpacingMeters: 80.0,
        avoidPoints: const [LatLng(37.0700, 37.3500)],
      );
      expect(samples.length, greaterThanOrEqualTo(3));
      for (final s in samples) {
        expect(s.bearingDegrees, closeTo(90.0, 0.5));
      }

      // Zoom arttıkça (12 -> 15 -> 18) ok boyutu ve çizgi kalınlığı aynı oranda büyümeli,
      // saha metre aralığı ise ekran sıklığını sabit tutmak için ters orantılı daralmalı.
      final z12 = ServiceMapView.zoomStyleFor(12.0);
      final z15 = ServiceMapView.zoomStyleFor(15.0);
      final z18 = ServiceMapView.zoomStyleFor(18.0);

      expect(z12.primaryArrowSizeDp, lessThan(z15.primaryArrowSizeDp));
      expect(z15.primaryArrowSizeDp, lessThan(z18.primaryArrowSizeDp));
      expect(z12.activeCoreWidthDp, lessThan(z15.activeCoreWidthDp));
      expect(z15.activeCoreWidthDp, lessThan(z18.activeCoreWidthDp));

      // Ok / rota çekirdek oranı her yakınlaştırmada ~1.18 civarında korunmalı
      expect(
        z12.primaryArrowSizeDp / z12.activeCoreWidthDp,
        closeTo(1.18, 0.14),
      );
      expect(
        z15.primaryArrowSizeDp / z15.activeCoreWidthDp,
        closeTo(1.18, 0.14),
      );
      expect(
        z18.primaryArrowSizeDp / z18.activeCoreWidthDp,
        closeTo(1.18, 0.14),
      );

      expect(z12.primarySpacingMeters, greaterThan(z15.primarySpacingMeters));
      expect(z15.primarySpacingMeters, greaterThan(z18.primarySpacingMeters));
    },
  );
}
