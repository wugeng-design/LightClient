import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/core.dart';

/// 首页头部组件
///
/// 显示：
/// - 用户头像
/// - 问候语
/// - "全部课程"入口按钮（运营/财务角色隐藏）
class HomeHeader extends ConsumerWidget {
  const HomeHeader({
    super.key,
    this.onAllCoursesPressed,
  });

  /// 点击"全部课程"回调
  final VoidCallback? onAllCoursesPressed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = AppTheme.of(ref);
    final l10n = AppLocalizations.of(context);
    final user = ref.watch(currentUserProvider);
    // 运营（机构员工）和财务角色隐藏"全部课程"按钮
    final isFinance = ref.watch(isFinanceProvider);
    final isOrgStaff = ref.watch(isOrgStaffProvider);
    final hideAllCourses = isFinance || isOrgStaff;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Row(
        children: [
          // 用户头像
          AvatarWidget(
            imageUrl: user?.avatar,
            name: user?.nickname ?? '',
            size: 40,
          ),
          const SizedBox(width: 12),

          // 问候语 - Figma: "Hi，[name]" + "继续您的学习之旅~"
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.homeGreeting(user?.nickname ?? l10n.defaultUserName),
                  style: AppTypography.titleMedium.copyWith(
                    color: theme.textPrimary,
                    fontWeight: FontWeight.w600,
                    fontSize: 20,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  // 大使/教师/管理员显示"教学之旅"，学生显示"学习之旅"
                  (user?.isTeacher ?? false) || (user?.isAdmin ?? false) || (user?.isSeniorTeacher ?? false)
                      ? l10n.homeGreetingSubtitleTeaching
                      : l10n.homeGreetingSubtitle,
                  style: AppTypography.bodySmall.copyWith(
                    color: theme.textSecondary,
                  ),
                ),
              ],
            ),
          ),

          // 全部课程按钮 - Figma: 日历图标 + "全部课程"
          // 运营/财务角色隐藏
          if (!hideAllCourses)
            TextButton(
              onPressed: onAllCoursesPressed,
              style: TextButton.styleFrom(
                foregroundColor: theme.textPrimary,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.calendar_today_outlined,
                    size: 16,
                    color: theme.textPrimary,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    l10n.allCourses,
                    style: AppTypography.labelMedium.copyWith(
                      color: theme.textPrimary,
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
