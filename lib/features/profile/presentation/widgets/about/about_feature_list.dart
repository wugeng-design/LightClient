import 'package:flutter/material.dart';

import '../../../../../core/core.dart';

/// 功能描述数据类
class AboutFeature {
  final IconData icon;
  final String title;
  final String description;

  const AboutFeature({
    required this.icon,
    required this.title,
    required this.description,
  });
}

/// 功能列表组件
class AboutFeatureList extends StatelessWidget {
  const AboutFeatureList({
    super.key,
    required this.theme,
  });

  final AppThemeExtension theme;

  @override
  Widget build(BuildContext context) {
    final features = [
      const AboutFeature(
        icon: Icons.video_library_outlined,
        title: '在线课程',
        description: '丰富的课程资源，随时随地学习',
      ),
      const AboutFeature(
        icon: Icons.chat_bubble_outline,
        title: '即时通讯',
        description: '与老师、同学实时交流互动',
      ),
      const AboutFeature(
        icon: Icons.workspace_premium_outlined,
        title: '学习空间',
        description: '个性化的学习管理和进度追踪',
      ),
    ];

    return Column(
      children: features
          .map((feature) => Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: _AboutFeatureItem(theme: theme, feature: feature),
              ))
          .toList(),
    );
  }
}

/// 功能项组件
class _AboutFeatureItem extends StatelessWidget {
  const _AboutFeatureItem({
    required this.theme,
    required this.feature,
  });

  final AppThemeExtension theme;
  final AboutFeature feature;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.border),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: theme.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              feature.icon,
              color: theme.primary,
              size: 24,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  feature.title,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: theme.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  feature.description,
                  style: TextStyle(
                    fontSize: 14,
                    color: theme.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
