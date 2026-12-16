import 'package:flutter/material.dart';

/// DecisionFlow Grup 5 ortak renk paleti ve Material 3 teması.
///
/// Şerife (Harita Ekranı) ve Elif (Yoklama, Acil Durum, Ne Olurdu, Bildirimler)
/// ekranlarının tutarlı görünmesi ve şoförün yolda tek elle yüksek kontrastla
/// kullanabilmesi için tasarlanmıştır.
class AppTheme {
  AppTheme._();

  // Ortak renk sabitleri (Harita polylines & UI bileşenleri için)
  static const Color primaryBlue = Color(0xFF1565C0); // Normal rota & ana tema
  static const Color primaryDark = Color(0xFF0D47A1);
  static const Color emergencyRed = Color(0xFFD32F2F); // Acil durum & acil rota
  static const Color emergencyRedDark = Color(0xFFB71C1C);
  static const Color savingsGreen = Color(0xFF1B8A5A); // Süre & yakıt tasarrufu
  static const Color warningAmber = Color(0xFFE65100); // Yoğunluk / gecikme
  static const Color oldRouteGrey = Color(0xFF94A3B8); // Eski rota kesikli gri
  static const Color passedRouteFaded = Color(0xFF9DB4CE); // Geçilen yol (Google Maps soluk mavi-gri)
  static const Color scaffoldBg = Color(0xFFF4F6FA);
  static const Color cardBorder = Color(0xFFE2E8F0);
  static const Color textPrimary = Color(0xFF0F172A);
  static const Color textSecondary = Color(0xFF475569);

  static ThemeData get lightTheme {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: primaryBlue,
      primary: primaryBlue,
      error: emergencyRed,
      surface: Colors.white,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: scaffoldBg,
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.white,
        foregroundColor: textPrimary,
        elevation: 0,
        scrolledUnderElevation: 1,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: textPrimary,
          fontSize: 19,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.1,
          fontFeatures: [FontFeature.disable('liga')],
        ),
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: cardBorder),
        ),
        margin: EdgeInsets.zero,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.white,
        elevation: 6,
        height: 70,
        indicatorColor: primaryBlue.withValues(alpha: 0.14),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? primaryBlue : textSecondary,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? primaryBlue : textSecondary,
            size: 24,
          );
        }),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primaryBlue,
          foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(50),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: primaryBlue,
        inactiveTrackColor: primaryBlue.withValues(alpha: 0.18),
        thumbColor: primaryBlue,
        overlayColor: primaryBlue.withValues(alpha: 0.14),
        trackHeight: 6,
      ),
    );
  }
}
