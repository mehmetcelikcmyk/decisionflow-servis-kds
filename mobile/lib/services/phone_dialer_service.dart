import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// Telefonun yerel arama ekranini acip numarayi tus takimina yerlestirir.
class PhoneDialerService {
  PhoneDialerService._();

  static String sanitizePhone(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    final hasPlus = trimmed.startsWith('+');
    final digits = trimmed.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return '';
    return hasPlus ? '+$digits' : digits;
  }

  static Future<bool> openDialer(
    BuildContext context,
    String rawPhone, {
    String? label,
  }) async {
    final number = sanitizePhone(rawPhone);
    if (number.isEmpty) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Geçerli bir telefon numarası bulunamadı.')),
        );
      }
      return false;
    }

    final telUri = Uri(scheme: 'tel', path: number);
    try {
      final launched = await launchUrl(
        telUri,
        mode: LaunchMode.externalApplication,
      );
      if (launched) return true;
    } catch (_) {
      // Test veya masaustu ortaminda asagidaki geri bildirime dus
    }

    if (context.mounted) {
      final prefix = (label != null && label.isNotEmpty) ? '$label • ' : '';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${prefix}Arama ekranı yönlendirildi $number'),
          duration: const Duration(seconds: 2),
        ),
      );
    }
    return false;
  }
}
