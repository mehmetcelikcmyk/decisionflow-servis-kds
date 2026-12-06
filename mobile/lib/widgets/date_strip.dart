import 'package:flutter/material.dart';

import '../state/kds_controller.dart';
import '../theme/app_theme.dart';

/// Hem Veli hem Şoför yoklama ekranında kullanılan tek satırlık sade tarih şeridi.
class AttendanceDateStrip extends StatelessWidget {
  const AttendanceDateStrip({
    super.key,
    required this.controller,
    this.statusDotBuilder,
  });

  final KdsController controller;

  /// Belirli bir tarih için küçük durum noktası (örn. yeşil = geliyor, turuncu = gelmeyecek).
  final Color? Function(DateTime date)? statusDotBuilder;

  Future<void> _pickCustomDate(BuildContext context) async {
    final today = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: controller.selectedDate,
      firstDate: today.subtract(const Duration(days: 7)),
      lastDate: today.add(const Duration(days: 60)),
    );
    if (picked != null) {
      await controller.selectDate(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dates = controller.quickDates;

    return SizedBox(
      height: 58,
      child: Row(
        children: [
          Expanded(
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: dates.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final date = dates[index];
                final isSelected =
                    KdsController.isSameDay(date, controller.selectedDate);
                final dotColor = statusDotBuilder?.call(date);

                return InkWell(
                  key: Key('date_chip_${KdsController.dateKey(date)}'),
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => controller.selectDate(date),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    constraints: const BoxConstraints(minWidth: 78),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected ? AppTheme.primaryBlue : Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isSelected
                            ? AppTheme.primaryBlue
                            : AppTheme.cardBorder,
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          KdsController.formatWeekdayLabel(date),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: isSelected
                                ? Colors.white70
                                : AppTheme.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              KdsController.formatShortTurkishDate(date),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: isSelected
                                    ? Colors.white
                                    : AppTheme.textPrimary,
                              ),
                            ),
                            if (dotColor != null) ...[
                              const SizedBox(width: 4),
                              Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: isSelected ? Colors.white : dotColor,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(width: 8),
          InkWell(
            key: const Key('open_calendar_picker_button'),
            borderRadius: BorderRadius.circular(12),
            onTap: () => _pickCustomDate(context),
            child: Container(
              width: 46,
              height: 58,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.cardBorder),
              ),
              child: const Icon(
                Icons.calendar_month_rounded,
                color: AppTheme.primaryBlue,
                size: 22,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
