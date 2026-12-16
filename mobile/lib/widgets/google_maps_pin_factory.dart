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
  static String? _cachedKey;
  static bool _keyChecked = false;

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

  static Future<String?> getGoogleMapsKey() async {
    if (_keyChecked) return _cachedKey;
    _keyChecked = true;
    try {
      final k = await _channel.invokeMethod<String>('getGoogleMapsKey');
      if (k != null && k.startsWith('AIza') && k.length > 20) {
        _cachedKey = k;
        _cachedHasKey = true;
      }
    } catch (_) {
      _cachedKey = null;
    }
    return _cachedKey;
  }
}

/// Hem FlutterMap hem GoogleMap kamerasini ortak tetiklemek icin kamera istegi modeli.
class MapCameraRequest {
  const MapCameraRequest({
    required this.lat,
    required this.lng,
    required this.zoom,
    required this.seq,
    this.tilt = 0.0,
    this.bearing = 0.0,
  });

  final double lat;
  final double lng;
  final double zoom;
  final int seq;
  final double tilt;
  final double bearing;
}

/// Resmi Google Maps SDK icin yuksek cozunurluklu ozel isaretci ureticisi.
class GoogleMapsPinFactory {
  GoogleMapsPinFactory._();

  static final Map<String, gmaps.BitmapDescriptor> _cache = {};

  static Future<gmaps.BitmapDescriptor> busPin({
    required String plate,
    required bool isEmergency,
  }) async {
    final key = 'bus_v3_${plate}_$isEmergency';
    if (_cache.containsKey(key)) return _cache[key]!;

    final bg = isEmergency ? const Color(0xFFD93025) : const Color(0xFF1A73E8);
    final bytes = await _drawToPng(
      width: 156,
      height: 122,
      paintFn: (canvas, _) {
        final pillRect = RRect.fromRectAndRadius(
          const Rect.fromLTWH(12, 4, 132, 32),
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
          rect: const Rect.fromLTWH(16, 4, 124, 32),
          color: Colors.white,
          fontSize: 16.5,
          weight: FontWeight.w900,
        );

        const center = Offset(78, 78);
        canvas.drawCircle(
          center.translate(0, 3),
          34,
          Paint()..color = Colors.black.withValues(alpha: 0.26),
        );
        canvas.drawCircle(center, 33, Paint()..color = Colors.white);
        canvas.drawCircle(center, 28, Paint()..color = bg);

        _drawMaterialIcon(
          canvas,
          icon: isEmergency
              ? Icons.emergency_share_rounded
              : Icons.directions_bus_filled_rounded,
          center: center,
          size: 32,
          color: Colors.white,
        );
      },
    );

    final desc = gmaps.BitmapDescriptor.bytes(bytes, width: 70, height: 55);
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
        'st_v3_${order}_${isSkipped}_${isBoarded}_${isNext}_$hasHealthAlert';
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
      width: 84,
      height: 84,
      paintFn: (canvas, _) {
        const center = Offset(42, 42);
        canvas.drawCircle(
          center.translate(0, 2.5),
          33,
          Paint()..color = Colors.black.withValues(alpha: 0.24),
        );
        canvas.drawCircle(center, 32, Paint()..color = ring);
        canvas.drawCircle(center, 26.5, Paint()..color = fill);

        if (isBoarded && !isSkipped) {
          _drawMaterialIcon(
            canvas,
            icon: Icons.check_rounded,
            center: center,
            size: 30,
            color: Colors.white,
          );
        } else {
          _drawCenteredText(
            canvas,
            text: label,
            rect: Rect.fromCircle(center: center, radius: 24),
            color: fg,
            fontSize: label.length > 1 ? 20 : 24,
            weight: FontWeight.w900,
          );
        }

        if (hasHealthAlert && !isSkipped) {
          const alertCenter = Offset(64, 18);
          canvas.drawCircle(alertCenter, 11, Paint()..color = Colors.white);
          canvas.drawCircle(
            alertCenter,
            8.5,
            Paint()..color = const Color(0xFFD93025),
          );
        }
      },
    );

    final px = isNext ? 38.0 : (isSkipped ? 28.0 : 34.0);
    final desc = gmaps.BitmapDescriptor.bytes(bytes, width: px, height: px);
    _cache[key] = desc;
    return desc;
  }

  static Future<gmaps.BitmapDescriptor> schoolPin() async {
    const key = 'school_pin_v3';
    if (_cache.containsKey(key)) return _cache[key]!;

    final bytes = await _drawToPng(
      width: 112,
      height: 106,
      paintFn: (canvas, _) {
        final badge = RRect.fromRectAndRadius(
          const Rect.fromLTWH(16, 4, 80, 27),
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
          rect: const Rect.fromLTWH(16, 4, 80, 27),
          color: Colors.white,
          fontSize: 15,
          weight: FontWeight.w900,
        );

        const center = Offset(56, 68);
        canvas.drawCircle(
          center.translate(0, 2.5),
          31,
          Paint()..color = Colors.black.withValues(alpha: 0.24),
        );
        canvas.drawCircle(center, 30, Paint()..color = Colors.white);
        canvas.drawCircle(center, 26, Paint()..color = const Color(0xFF1E8E3E));

        _drawMaterialIcon(
          canvas,
          icon: Icons.school_rounded,
          center: center,
          size: 28,
          color: Colors.white,
        );
      },
    );

    final desc = gmaps.BitmapDescriptor.bytes(bytes, width: 50, height: 47);
    _cache[key] = desc;
    return desc;
  }

  static Future<gmaps.BitmapDescriptor> hospitalPin({
    required bool isTarget,
  }) async {
    final key = 'hosp_v3_$isTarget';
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
    final key = 'obs_v3_$isHeavyTraffic';
    if (_cache.containsKey(key)) return _cache[key]!;

    final bg =
        isHeavyTraffic ? const Color(0xFFE65100) : const Color(0xFFD93025);
    final bytes = await _drawToPng(
      width: 78,
      height: 78,
      paintFn: (canvas, _) {
        const center = Offset(39, 39);
        canvas.drawCircle(
          center.translate(0, 2),
          31,
          Paint()..color = Colors.black.withValues(alpha: 0.24),
        );
        canvas.drawCircle(center, 30, Paint()..color = Colors.white);
        canvas.drawCircle(center, 25, Paint()..color = bg);
        _drawMaterialIcon(
          canvas,
          icon: isHeavyTraffic
              ? Icons.traffic_rounded
              : Icons.do_not_disturb_on_rounded,
          center: center,
          size: 28,
          color: Colors.white,
        );
      },
    );

    final desc = gmaps.BitmapDescriptor.bytes(bytes, width: 35, height: 35);
    _cache[key] = desc;
    return desc;
  }

  /// Rota cizgisi icinde gidis yonunu gosteren, zoom seviyesine gore boyutu orantili degisen
  /// 3B yol duzlemine yapisik (flat) Google Navigation stili beyaz chevron ok isaretcisi.
  static Future<gmaps.BitmapDescriptor> routeDirectionArrowPin({
    required Color casingColor,
    required bool isPrimary,
    required double sizeDp,
  }) async {
    final quantizedDp = (sizeDp * 2.0).round() / 2.0;
    final key =
        'route_dir_chevron_v3_${casingColor.toARGB32()}_${isPrimary}_$quantizedDp';
    if (_cache.containsKey(key)) return _cache[key]!;

    final bytes = await _drawToPng(
      width: 64,
      height: 64,
      paintFn: (canvas, _) {
        final chevronPath = Path()
          ..moveTo(14, 43)
          ..lineTo(32, 19)
          ..lineTo(50, 43);

        // Rota borduruyle uyumlu dis kontur
        canvas.drawPath(
          chevronPath,
          Paint()
            ..color = casingColor.withValues(alpha: isPrimary ? 0.92 : 0.68)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 18.5
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );

        // Rota cekirdeginin tam icine oturan parlak beyaz yon seridi
        canvas.drawPath(
          chevronPath,
          Paint()
            ..color = Colors.white.withValues(alpha: isPrimary ? 0.98 : 0.88)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 11.5
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
      },
    );

    final desc = gmaps.BitmapDescriptor.bytes(
      bytes,
      width: quantizedDp,
      height: quantizedDp,
    );
    _cache[key] = desc;
    return desc;
  }

  static void _drawMaterialIcon(
    Canvas canvas, {
    required IconData icon,
    required Offset center,
    required double size,
    required Color color,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontSize: size,
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
          color: color,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(
      canvas,
      Offset(center.dx - painter.width / 2, center.dy - painter.height / 2),
    );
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
