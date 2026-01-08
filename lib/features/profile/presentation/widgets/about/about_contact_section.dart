import 'package:flutter/material.dart';

import '../../../../../core/config/app_constants.dart';
import '../../../../../core/core.dart';

/// 联系我们区块组件
class AboutContactSection extends StatelessWidget {
  const AboutContactSection({
    super.key,
    required this.theme,
  });

  final AppThemeExtension theme;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.contactUs,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: theme.textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          _AboutContactItem(
            theme: theme,
            icon: Icons.email_outlined,
            label: l10n.email,
            value: AppBrand.supportEmail,
          ),
          // 只在有官网时显示
          if (AppBrand.websiteUrl != null) ...[
            const SizedBox(height: 8),
            _AboutContactItem(
              theme: theme,
              icon: Icons.language_outlined,
              label: l10n.website,
              value: AppBrand.websiteUrl!,
            ),
          ],
          // 只在有客服电话时显示
          if (AppBrand.supportPhone != null) ...[
            const SizedBox(height: 8),
            _AboutContactItem(
              theme: theme,
              icon: Icons.phone_outlined,
              label: l10n.phone,
              value: AppBrand.supportPhone!,
            ),
          ],
        ],
      ),
    );
  }
}

/// 联系项组件
class _AboutContactItem extends StatelessWidget {
  const _AboutContactItem({
    required this.theme,
    required this.icon,
    required this.label,
    required this.value,
  });

  final AppThemeExtension theme;
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18, color: theme.textSecondary),
        const SizedBox(width: 8),
        Text(
          '$label: ',
          style: TextStyle(
            fontSize: 14,
            color: theme.textSecondary,
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: TextStyle(
              fontSize: 14,
              color: theme.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}
