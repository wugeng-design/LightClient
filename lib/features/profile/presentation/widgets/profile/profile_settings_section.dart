import 'package:flutter/material.dart';

import '../../../../../core/core.dart';

/// 设置项数据模型
class ProfileSettingItem {
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;
  final Color? iconColor;

  const ProfileSettingItem({
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.iconColor,
  });
}

/// 设置分区组件
class ProfileSettingsSection extends StatelessWidget {
  const ProfileSettingsSection({
    super.key,
    required this.theme,
    required this.title,
    required this.items,
  });

  final AppThemeExtension theme;
  final String title;
  final List<ProfileSettingItem> items;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            title,
            style: AppTypography.labelMedium.copyWith(
              color: theme.textSecondary,
            ),
          ),
        ),
        Container(
          decoration: BoxDecoration(
            color: theme.surface,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: items.asMap().entries.map((entry) {
              final index = entry.key;
              final item = entry.value;
              final isLast = index == items.length - 1;

              return Column(
                children: [
                  _ProfileSettingItemTile(theme: theme, item: item),
                  if (!isLast)
                    Divider(
                      height: 1,
                      indent: 52,
                      color: theme.border,
                    ),
                ],
              );
            }).toList(),
          ),
        ),
      ],
    );
  }
}

/// 设置项组件
class _ProfileSettingItemTile extends StatelessWidget {
  const _ProfileSettingItemTile({
    required this.theme,
    required this.item,
  });

  final AppThemeExtension theme;
  final ProfileSettingItem item;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: item.onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Icon(item.icon, size: 20, color: item.iconColor ?? theme.textSecondary),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                item.title,
                style: AppTypography.bodyMedium.copyWith(
                  color: theme.textPrimary,
                ),
              ),
            ),
            if (item.subtitle != null) ...[
              Text(
                item.subtitle!,
                style: AppTypography.bodySmall.copyWith(
                  color: theme.textSecondary,
                ),
              ),
              const SizedBox(width: 4),
            ],
            Icon(Icons.chevron_right, size: 20, color: theme.textSecondary),
          ],
        ),
      ),
    );
  }
}
