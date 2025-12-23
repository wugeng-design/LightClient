import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/i18n/app_localizations.dart';
import '../../../core/themes/themes.dart';
import '../../../core/utils/url_validator.dart';

/// 首页顶部欢迎区组件
///
/// 功能职责：
/// - 显示用户头像和欢迎语
/// - 根据用户角色显示不同的欢迎语副标题
/// - 显示"全部课程"链接
///
/// 设计规范：
/// - 背景：白色
/// - 内边距：20px
/// - 头像：50×50 圆形
/// - 问候语：20px Semibold
/// - 副标题：14px Regular
/// - "全部课程"：15px Medium + 图标22×22
class HomeHeader extends ConsumerWidget {
  const HomeHeader({
    super.key,
    required this.userName,
    this.avatarUrl,
    this.isTeacherOrAdmin = false,
    this.onAllCoursesPressed,
  });

  /// 用户名
  final String userName;

  /// 头像URL
  final String? avatarUrl;

  /// 是否是教师或管理员（大使/教师/管理员）
  /// - true: 显示"继续您的教学之旅~"
  /// - false: 显示"继续您的学习之旅~"
  final bool isTeacherOrAdmin;

  /// 点击"全部课程"回调
  final VoidCallback? onAllCoursesPressed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = AppTheme.of(ref);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      color: theme.surface,
      child: Row(
        children: [
          // 用户头像
          Container(
            width: AppDimensions.avatarSize50,
            height: AppDimensions.avatarSize50,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: theme.surfaceVariant,
              image: UrlValidator.isValidNetworkUrl(avatarUrl)
                  ? DecorationImage(
                      image: NetworkImage(avatarUrl!),
                      fit: BoxFit.cover,
                      onError: (_, __) {},
                    )
                  : null,
            ),
            child: !UrlValidator.isValidNetworkUrl(avatarUrl)
                ? Icon(
                    Icons.person,
                    size: 30,
                    color: theme.textSecondary,
                  )
                : null,
          ),

          const SizedBox(width: 12),

          // 欢迎语
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  AppLocalizations.of(context).homeGreeting(userName),
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                    color: theme.textPrimary,
                    height: 22 / 20,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  isTeacherOrAdmin
                      ? AppLocalizations.of(context).homeGreetingSubtitleTeaching
                      : AppLocalizations.of(context).homeGreetingSubtitle,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w400,
                    color: theme.textPrimary,
                    height: 22 / 14,
                  ),
                ),
              ],
            ),
          ),

          // "全部课程"链接
          InkWell(
            onTap: onAllCoursesPressed,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // 日历图标（这里用Material图标代替，实际应使用设计稿中的图标）
                Icon(
                  Icons.calendar_month_outlined,
                  size: 22,
                  color: theme.textPrimary,
                ),
                const SizedBox(width: 6),
                Text(
                  AppLocalizations.of(context).allCourses,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: theme.textPrimary,
                    height: 22 / 15,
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
