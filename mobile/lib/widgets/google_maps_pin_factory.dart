import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gmaps;

import '../theme/app_theme.dart';

/// Android uzerinde Google Maps API anahtarinin tanimli olup olmadigini guvenle denetler.
class NativeMapsConfig {
  NativeMapsConfig._();

  static const MethodChannel _channel =
      MethodChannel('tr.edu.gibtu.decisionflow/config');
  static bool? _cachedHasKey;

  static bool? get cachedHasKey => _cachedHasKey;

  static Future<bool> hasGoogleMapsKey() async {
    if (_cachedHasKey != null) return _cachedHasKey!;
    try {
      final ok = await _channel.invokeMethod<bool>('hasGoogleMapsKey');
      _cachedHasKey = ok ?? false;
    } catch (_) {
      _cachedHasKey = false;
    }
    return _cachedHasKey!;
  }
}

/// Hem FlutterMap hem GoogleMap kamerasini ortak tetiklemek icin kamera istegi modeli.
class MapCameraRequest {
  const MapCameraRequest({
    required this.lat,
    required this.lng,
    required this.zoom,
    required this.seq,
  });

  final double lat;
  final double lng;
  final double zoom;
  final int seq;
}

/// Resmi Google Maps SDK icin yuksek cozunurluklu ozel isaretci ureticisi.
class GoogleMapsPinFactory {
  GoogleMapsPinFactory._();

  static final Map<String, gmaps.BitmapDescriptor> _cache = {};

  static Future<gmaps.BitmapDescriptor> busPin({
    required String plate,
    required bool isEmergency,
  }) async {
    final key = 'bus_${plate}_$isEmergency';
    if (_cache.containsKey(key)) return _cache[key]!;

    final bg = isEmergency ? const Color(0xFFD93025) : const Color(0xFF1A73E8);
    final darkBorder =
        isEmergency ? const Color(0xFF8C1D18) : const Color(0xFF174EA6);
    final bytes = await _drawToPng(
      width: 152,
      height: 118,
      paintFn: (canvas, _) {
        // Ust plaka kapsulu
        final pillRect = RRect.fromRectAndRadius(
          const Rect.fromLTWH(12, 4, 128, 32),
          const Radius.circular(11),
        );
        canvas.drawRRect(
          pillRect.shift(const Offset(0, 2)),
          Paint()..color = Colors.black.withValues(alpha: 0.22),
        );
        canvas.drawRRect(pillRect, Paint()..color = bg);
        canvas.drawRRect(
          pillRect,
          Paint()
            ..color = Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3,
        );
        _drawCenteredText(
          canvas,
          text: plate,
          rect: const Rect.fromLTWH(16, 4, 120, 32),
          color: Colors.white,
          fontSize: 16.5,
          weight: FontWeight.w900,
        );

        // Daire govde
        const center = Offset(76, 76);
        canvas.drawCircle(
          center.translate(0, 3),
          33,
          Paint()..color = Colors.black.withValues(alpha: 0.26),
        );
        canvas.drawCircle(center, 32, Paint()..color = Colors.white);
        canvas.drawCircle(center, 28, Paint()..color = darkBorder);
        canvas.drawCircle(center, 26, Paint()..color = bg);

        // Vektorel servis otobusu ikonu
        final busBody = RRect.fromRectAndRadius(
          Rect.fromCenter(center: center.translate(0, -1), width: 26, height: 24),
          const Radius.circular(5),
        );
        canvas.drawRRect(busBody, Paint()..color = Colors.white);
        // On cam
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: center.translate(0, -5),
              width: 20,
              height: 9,
            ),
            const Radius.circular(2.5),
          ),
          Paint()..color = bg,
        );
        // Farlar
        canvas.drawCircle(
          center.translate(-7, 5),
          2.3,
          Paint()..color = bg,
        );
        canvas.drawCircle(
          center.translate(7, 5),
          2.3,
          Paint()..color = bg,
        );
        // Tekerlekler
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(center.dx - 10, center.dy + 10, 5, 4),
            const Radius.circular(1.5),
          ),
          Paint()..color = Colors.white,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(center.dx + 5, center.dy + 10, 5, 4),
            const Radius.circular(1.5),
          ),
          Paint()..color = Colors.white,
        );
      },
    );

    final desc = gmaps.BitmapDescriptor.bytes(bytes, width: 68, height: 53);
    _cache[key] = desc;
    return desc;
  }

  static Future<gmaps.BitmapDescriptor> studentStopPin({
    required int? order,
    required bool isSkipped,
    required bool isBoarded,
    required bool isNext,
    required bool hasHealthAlert,
  }) async {
    final key =
        'st_${order}_${isSkipped}_${isBoarded}_${isNext}_$hasHealthAlert';
    if (_cache.containsKey(key)) return _cache[key]!;

    final Color fill;
    final Color ring;
    final Color fg;
    final String label;

    if (isSkipped) {
      fill = const Color(0xFFE2E8F0);
      ring = AppTheme.oldRouteGrey;
      fg = AppTheme.textSecondary;
      label = '-';
    } else if (isBoarded) {
      fill = const Color(0xFF1E8E3E);
      ring = Colors.white;
      fg = Colors.white;
      label = '';
    } else if (isNext) {
      fill = const Color(0xFF0D47A1);
      ring = const Color(0xFFFFD54F);
      fg = Colors.white;
      label = '${order ?? "•"}';
    } else {
      fill = const Color(0xFF1A73E8);
      ring = Colors.white;
      fg = Colors.white;
      label = '${order ?? "•"}';
    }

    final bytes = await _drawToPng(
      width: 80,
      height: 80,
      paintFn: (canvas, _) {
        const center = Offset(40, 40);
        canvas.drawCircle(
          center.translate(0, 2.5),
          31,
          Paint()..color = Colors.black.withValues(alpha: 0.24),
        );
        canvas.drawCircle(center, 30, Paint()..color = ring);
        canvas.drawCircle(center, 25, Paint()..color = fill);

        if (isBoarded && !isSkipped) {
          final checkPath = Path()
            ..moveTo(29, 40)
            ..lineTo(37, 48)
            ..lineTo(52, 32);
          canvas.drawPath(
            checkPath,
            Paint()
              ..color = Colors.white
              ..style = PaintingStyle.stroke
              ..strokeWidth = 5
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        } else {
          _drawCenteredText(
            canvas,
            text: label,
            rect: Rect.fromCircle(center: center, radius: 22),
            color: fg,
            fontSize: label.length > 1 ? 18 : 22,
            weight: FontWeight.w900,
          );
        }

        if (hasHealthAlert && !isSkipped) {
          const alertCenter = Offset(61, 17);
          canvas.drawCircle(alertCenter, 10.5, Paint()..color = Colors.white);
          canvas.drawCircle(
            alertCenter,
            8,
            Paint()..color = const Color(0xFFD93025),
          );
        }
      },
    );

    final px = isNext ? 38.0 : (isSkipped ? 28.0 : 33.0);
    final desc = gmaps.BitmapDescriptor.bytes(bytes, width: px, height: px);
    _cache[key] = desc;
    return desc;
  }

  static Future<gmaps.BitmapDescriptor> schoolPin() async {
    const key = 'school_pin_v2';
    if (_cache.containsKey(key)) return _cache[key]!;

    final bytes = await _drawToPng(
      width: 108,
      height: 102,
      paintFn: (canvas, _) {
        final badge = RRect.fromRectAndRadius(
          const Rect.fromLTWH(16, 4, 76, 26),
          const Radius.circular(9),
        );
        canvas.drawRRect(badge, Paint()..color = const Color(0xFF1E8E3E));
        canvas.drawRRect(
          badge,
          Paint()
            ..color = Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5,
        );
        _drawCenteredText(
          canvas,
          text: 'OKUL',
          rect: const Rect.fromLTWH(16, 4, 76, 26),
          color: Colors.white,
          fontSize: 14.5,
          weight: FontWeight.w900,
        );

        const center = Offset(54, 66);
        canvas.drawCircle(
          center.translate(0, 2.5),
          30,
          Paint()..color = Colors.black.withValues(alpha: 0.24),
        );
        canvas.drawCircle(center, 29, Paint()..color = Colors.white);
        canvas.drawCircle(center, 25, Paint()..color = const Color(0xFF1E8E3E));

        // Vektorel okul catisi ve binasi
        final roof = Path()
          ..moveTo(54, 49)
          ..lineTo(39, 60)
          ..lineTo(69, 60)
          ..close();
        canvas.drawPath(roof, Paint()..color = Colors.white);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(43, 60, 22, 16),
            const Radius.circular(2),
          ),
          Paint()..color = Colors.white,
        );
        canvas.drawRect(
          const Rect.fromLTWH(51, 66, 6, 10),
          Paint()..color = const Color(0xFF1E8E3E),
        );
      },
    );

    final desc = gmaps.BitmapDescriptor.bytes(bytes, width: 48, height: 46);
    _cache[key] = desc;
    return desc;
  }

  static Future<gmaps.BitmapDescriptor> hospitalPin({
    required bool isTarget,
  }) async {
    final key = 'hosp_$isTarget';
    if (_cache.containsKey(key)) return _cache[key]!;

    final bg = isTarget ? const Color(0xFFD93025) : Colors.white;
    final fg = isTarget ? Colors.white : const Color(0xFFD93025);

    final bytes = await _drawToPng(
      width: 80,
      height: 80,
      paintFn: (canvas, _) {
        final box = RRect.fromRectAndRadius(
          const Rect.fromLTWH(8, 8, 64, 64),
          const Radius.circular(16),
        );
        canvas.drawRRect(
          box.shift(const Offset(0, 2)),
          Paint()..color = Colors.black.withValues(alpha: 0.22),
        );
        canvas.drawRRect(box, Paint()..color = bg);
        canvas.drawRRect(
          box,
          Paint()
            ..color = isTarget ? Colors.white : const Color(0xFFD93025)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 5,
        );
        _drawCenteredText(
          canvas,
          text: 'H',
          rect: const Rect.fromLTWH(8, 8, 64, 64),
          color: fg,
          fontSize: 31,
          weight: FontWeight.w900,
        );
      },
    );

    final px = isTarget ? 40.0 : 32.0;
    final desc = gmaps.BitmapDescriptor.bytes(bytes, width: px, height: px);
    _cache[key] = desc;
    return desc;
  }

  static Future<gmaps.BitmapDescriptor> obstaclePin({
    required bool isHeavyTraffic,
  }) async {
    final key = 'obs_$isHeavyTraffic';
    if (_cache.containsKey(key)) return _cache[key]!;

    final bg =
        isHeavyTraffic ? const Color(0xFFE65100) : const Color(0xFFD93025);
    final bytes = await _drawToPng(
      width: 76,
      height: 76,
      paintFn: (canvas, _) {
        const center = Offset(38, 38);
        canvas.drawCircle(
          center.translate(0, 2),
          30,
          Paint()..color = Colors.black.withValues(alpha: 0.24),
        );
        canvas.drawCircle(center, 29, Paint()..color = Colors.white);
        canvas.drawCircle(center, 24, Paint()..color = bg);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(23, 34, 30, 8),
            const Radius.circular(4),
          ),
          Paint()..color = Colors.white,
        );
      },
    );

    final desc = gmaps.BitmapDescriptor.bytes(bytes, width: 34, height: 34);
    _cache[key] = desc;
    return desc;
  }

  static void _drawCenteredText(
    Canvas canvas, {
    required String text,
    required Rect rect,
    required Color color,
    required double fontSize,
    required FontWeight weight,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: weight,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout(maxWidth: rect.width);

    final offset = Offset(
      rect.left + (rect.width - painter.width) / 2,
      rect.top + (rect.height - painter.height) / 2,
    );
    painter.paint(canvas, offset);
  }

  static Future<Uint8List> _drawToPng({
    required int width,
    required int height,
    required void Function(Canvas canvas, Size size) paintFn,
  }) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    paintFn(canvas, Size(width.toDouble(), height.toDouble()));
    final picture = recorder.endRecording();
    final image = await picture.toImage(width, height);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    return byteData!.buffer.asUint8List();
  }
}
