import 'package:flutter/material.dart';

import '../models/kds_models.dart';
import '../state/kds_controller.dart';
import '../theme/app_theme.dart';

/// 4. Sekme: Otomatik Bildirim Geçmişi Ekranı.
///
/// Acil durum, durak atlama veya rota değişimi gerçekleştiğinde veli ve
/// okul yönetimine oluşturulan otomatik bildirim mesajlarını saat damgasıyla
/// ve kategori filtreleriyle listeler.
class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key, required this.controller});

  final KdsController controller;

  @override
  Widget build(BuildContext context) {
    final items = controller.filteredNotifications;

    return Column(
      children: [
        // Özet ve kategori filtre çipleri
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _FilterChipItem(
                  label: 'Tümü (${controller.notifications.length})',
                  selected: controller.notificationFilter == 'tumu',
                  onTap: () => controller.setNotificationFilter('tumu'),
                ),
                const SizedBox(width: 8),
                _FilterChipItem(
                  label: 'Acil Durum',
                  selected: controller.notificationFilter == 'acil_durum',
                  onTap: () => controller.setNotificationFilter('acil_durum'),
                ),
                const SizedBox(width: 8),
                _FilterChipItem(
                  label: 'Durak Atlama',
                  selected: controller.notificationFilter == 'durak_atlama',
                  onTap: () => controller.setNotificationFilter('durak_atlama'),
                ),
                const SizedBox(width: 8),
                _FilterChipItem(
                  label: 'Rota Değişimi',
                  selected: controller.notificationFilter == 'rota_degisimi',
                  onTap: () =>
                      controller.setNotificationFilter('rota_degisimi'),
                ),
                const SizedBox(width: 8),
                _FilterChipItem(
                  label: 'Sefer Bildirimi',
                  selected: controller.notificationFilter == 'sefer_bildirimi',
                  onTap: () =>
                      controller.setNotificationFilter('sefer_bildirimi'),
                ),
              ],
            ),
          ),
        ),

        // Bildirim listesi
        Expanded(
          child: items.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.notifications_none_rounded,
                          size: 48,
                          color: AppTheme.textSecondary.withValues(alpha: 0.6),
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'Bu kategoride henüz bildirim kaydı yok.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) =>
                      _NotificationCard(item: items[index]),
                ),
        ),
      ],
    );
  }
}

class _NotificationCard extends StatelessWidget {
  const _NotificationCard({required this.item});

  final NotificationItemModel item;

  Color get _categoryColor {
    switch (item.category) {
      case 'acil_durum':
        return AppTheme.emergencyRed;
      case 'durak_atlama':
        return AppTheme.warningAmber;
      default:
        return AppTheme.primaryBlue;
    }
  }

  IconData get _categoryIcon {
    switch (item.category) {
      case 'acil_durum':
        return Icons.emergency_rounded;
      case 'durak_atlama':
        return Icons.person_off_rounded;
      default:
        return Icons.alt_route_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = _categoryColor;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(_categoryIcon, color: color, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          item.categoryLabel,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: color,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.scaffoldBg,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          item.targetLabel,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                      ),
                      const Spacer(),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.access_time_rounded,
                            size: 13,
                            color: AppTheme.textSecondary,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            item.timestamp,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    item.message,
                    style: const TextStyle(
                      fontSize: 13.5,
                      color: AppTheme.textPrimary,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterChipItem extends StatelessWidget {
  const _FilterChipItem({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      selectedColor: AppTheme.primaryBlue,
      labelStyle: TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w700,
        color: selected ? Colors.white : AppTheme.textPrimary,
      ),
      onSelected: (_) => onTap(),
    );
  }
}
