import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Harita üzerindeki servis aracı pini.
class BusMarkerPin extends StatelessWidget {
  const BusMarkerPin({
    super.key,
    required this.plate,
    required this.isEmergency,
    required this.isSelected,
    required this.onTap,
  });

  final String plate;
  final bool isEmergency;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bgColor = isEmergency ? AppTheme.emergencyRed : AppTheme.primaryBlue;

    return GestureDetector(
      key: const Key('marker_bus'),
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.white, width: 1.5),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.28),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Text(
              plate,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 9.5,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.2,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Container(
            width: isSelected ? 40 : 36,
            height: isSelected ? 40 : 36,
            decoration: BoxDecoration(
              color: bgColor,
              shape: BoxShape.circle,
              border: Border.all(
                color: isSelected ? const Color(0xFFFFD54F) : Colors.white,
                width: isSelected ? 3 : 2.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: bgColor.withValues(alpha: 0.45),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: const Icon(
              Icons.directions_bus_filled_rounded,
              color: Colors.white,
              size: 20,
            ),
          ),
        ],
      ),
    );
  }
}

/// Öğrenci durağı pini: Alınacak (#sıra), Servise Bindi (✓) ve Atlanan (×)
/// durumlarını şoförün tek bakışta ayırabileceği yüksek kontrastlı pin.
class StudentStopMarkerPin extends StatelessWidget {
  const StudentStopMarkerPin({
    super.key,
    required this.studentId,
    required this.stopOrder,
    required this.isSkipped,
    required this.isBoarded,
    required this.isNextStop,
    required this.hasHealthAlert,
    required this.isSelected,
    required this.onTap,
  });

  final int studentId;
  final int? stopOrder;
  final bool isSkipped;
  final bool isBoarded;
  final bool isNextStop;
  final bool hasHealthAlert;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final Color fillColor;
    final Color borderColor;
    final Color contentColor;

    if (isSkipped) {
      fillColor = const Color(0xFFE2E8F0);
      borderColor = AppTheme.oldRouteGrey;
      contentColor = AppTheme.textSecondary;
    } else if (isBoarded) {
      fillColor = AppTheme.savingsGreen;
      borderColor = Colors.white;
      contentColor = Colors.white;
    } else if (isNextStop) {
      fillColor = AppTheme.primaryDark;
      borderColor = const Color(0xFFFFD54F);
      contentColor = Colors.white;
    } else {
      fillColor = AppTheme.primaryBlue;
      borderColor = Colors.white;
      contentColor = Colors.white;
    }

    final size = isSelected
        ? 36.0
        : (isNextStop ? 34.0 : (isSkipped ? 26.0 : 30.0));

    return GestureDetector(
      key: Key('marker_student_$studentId'),
      onTap: onTap,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          Container(
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: fillColor,
              shape: BoxShape.circle,
              border: Border.all(
                color: isSelected ? const Color(0xFFFFD54F) : borderColor,
                width: isSelected || isNextStop ? 2.8 : 2,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(
                    alpha: isSkipped ? 0.14 : 0.28,
                  ),
                  blurRadius: isNextStop ? 8 : 5,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: isSkipped
                ? Icon(
                    Icons.close_rounded,
                    color: contentColor,
                    size: 15,
                  )
                : isBoarded
                    ? Icon(
                        Icons.check_rounded,
                        color: contentColor,
                        size: 17,
                      )
                    : Text(
                        stopOrder != null ? '$stopOrder' : '•',
                        style: TextStyle(
                          color: contentColor,
                          fontSize: isNextStop ? 13 : 11.5,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
          ),
          if (hasHealthAlert && !isSkipped)
            Positioned(
              top: -2,
              right: -2,
              child: Container(
                width: 11,
                height: 11,
                decoration: BoxDecoration(
                  color: AppTheme.emergencyRed,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 1.5),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Okul pini.
class SchoolMarkerPin extends StatelessWidget {
  const SchoolMarkerPin({
    super.key,
    required this.isSelected,
    required this.onTap,
  });

  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      key: const Key('marker_school'),
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: const Color(0xFF312E81),
              borderRadius: BorderRadius.circular(7),
              border: Border.all(color: Colors.white, width: 1.2),
            ),
            child: const Text(
              'OKUL',
              style: TextStyle(
                color: Colors.white,
                fontSize: 9,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.4,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Container(
            width: isSelected ? 40 : 36,
            height: isSelected ? 40 : 36,
            decoration: BoxDecoration(
              color: const Color(0xFF312E81),
              borderRadius: BorderRadius.circular(11),
              border: Border.all(
                color: isSelected
                    ? const Color(0xFFFFD54F)
                    : const Color(0xFFFBBF24),
                width: 2.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF312E81).withValues(alpha: 0.35),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: const Icon(
              Icons.school_rounded,
              color: Colors.white,
              size: 20,
            ),
          ),
        ],
      ),
    );
  }
}

/// Hastane pini (normal durumda beyaz zemin kırmızı artı, acil hedef seçiliyse
/// canlı kırmızı zemin beyaz artı ile hemen öne çıkar).
class HospitalMarkerPin extends StatelessWidget {
  const HospitalMarkerPin({
    super.key,
    required this.hospitalId,
    required this.isRecommendedTarget,
    required this.isSelected,
    required this.onTap,
  });

  final int hospitalId;
  final bool isRecommendedTarget;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bg = isRecommendedTarget ? AppTheme.emergencyRed : Colors.white;
    final fg = isRecommendedTarget ? Colors.white : AppTheme.emergencyRed;
    final size = isRecommendedTarget ? 40.0 : (isSelected ? 36.0 : 32.0);

    return GestureDetector(
      key: Key('marker_hospital_$hospitalId'),
      onTap: onTap,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected
                ? const Color(0xFFFFD54F)
                : (isRecommendedTarget ? Colors.white : AppTheme.emergencyRed),
            width: isRecommendedTarget || isSelected ? 2.8 : 2,
          ),
          boxShadow: [
            BoxShadow(
              color: AppTheme.emergencyRed.withValues(
                alpha: isRecommendedTarget ? 0.45 : 0.22,
              ),
              blurRadius: isRecommendedTarget ? 10 : 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Icon(
          Icons.local_hospital_rounded,
          color: fg,
          size: isRecommendedTarget ? 22 : 18,
        ),
      ),
    );
  }
}

/// Haritaya şoför veya senaryo tarafından eklenen yol engeli pini.
class BlockedPointMarkerPin extends StatelessWidget {
  const BlockedPointMarkerPin({
    super.key,
    required this.index,
    required this.isHeavyTraffic,
    required this.isSelected,
    required this.onTap,
  });

  final int index;
  final bool isHeavyTraffic;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = isHeavyTraffic ? AppTheme.warningAmber : AppTheme.emergencyRed;
    final size = isSelected ? 38.0 : 34.0;

    return GestureDetector(
      key: Key('marker_obstacle_$index'),
      onTap: onTap,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(
            color: isSelected ? const Color(0xFFFFD54F) : Colors.white,
            width: 2.5,
          ),
          boxShadow: [
            BoxShadow(
              color: color.withValues(alpha: 0.45),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Icon(
          isHeavyTraffic
              ? Icons.traffic_rounded
              : Icons.do_not_disturb_on_rounded,
          color: Colors.white,
          size: 19,
        ),
      ),
    );
  }
}
