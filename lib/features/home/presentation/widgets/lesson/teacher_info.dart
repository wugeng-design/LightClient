import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../../core/themes/themes.dart';
import '../../../../../core/utils/url_validator.dart';

/// 老师信息组件
///
/// 功能职责：
/// - 显示授课教师信息
/// - 包含头像和名字
///
/// 设计规范：
/// - 头像：32×32 圆形
/// - 角色文字：12px Regular 灰色
/// - 姓名文字：13px Regular 黑色
/// - 间距：头像到文字 8px，角色到姓名 4px
class TeacherInfo extends ConsumerWidget {
  const TeacherInfo({
    super.key,
    required this.data,
  });

  final TeacherInfoData data;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = AppTheme.of(ref);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // 头像
        Container(
          width: AppDimensions.avatarSize32,
          height: AppDimensions.avatarSize32,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: theme.surfaceVariant,
            image: UrlValidator.isValidNetworkUrl(data.avatarUrl)
                ? DecorationImage(
                    image: NetworkImage(data.avatarUrl!),
                    fit: BoxFit.cover,
                    onError: (_, __) {},
                  )
                : null,
          ),
          child: !UrlValidator.isValidNetworkUrl(data.avatarUrl)
              ? Icon(
                  Icons.person,
                  size: 20,
                  color: theme.textSecondary,
                )
              : null,
        ),

        const SizedBox(width: 8),

        // 角色和姓名
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (data.role.isNotEmpty) ...[
                Text(
                  data.role,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w400,
                    color: theme.textSecondary,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 4),
              ],
              Text(
                data.name,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w400,
                  color: theme.textPrimary,
                  height: 1.2,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// 老师信息数据
class TeacherInfoData {
  const TeacherInfoData({
    required this.name,
    required this.role,
    this.avatarUrl,
  });

  /// 姓名
  final String name;

  /// 课节中的教学职责标签（如：教师、助教）
  /// 注意：这不是系统用户角色(user.role)，而是在本节课中的职责显示
  final String role;

  /// 头像URL
  final String? avatarUrl;
}
