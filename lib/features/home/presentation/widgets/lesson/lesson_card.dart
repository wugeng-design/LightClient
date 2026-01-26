import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../../core/themes/themes.dart';
import '../../../../../shared/domain/enums/lesson_type.dart';
import 'lesson_type_tag.dart';
import 'teacher_info.dart';

export '../../../../../shared/domain/enums/lesson_type.dart' show LessonType;

/// 小节卡片组件
///
/// 功能职责：
/// - 显示小节(Lesson)信息卡片
/// - 支持4种小节类型（直播、录播、图文、讨论）
/// - 显示授课教师信息（支持多位教师）
/// - 显示操作按钮
///
/// 数据层级：
/// 班级(Class) → 课程(Course) → 章节(Chapter) → 小节(Lesson)
///
/// 设计规范：
/// - 圆角：8px
/// - 内边距：16px
/// - 间距：16px
/// - 背景：白色
/// - 无阴影
class LessonCard extends ConsumerWidget {
  const LessonCard({
    super.key,
    required this.lessonType,
    required this.courseName,
    required this.lessonName,
    required this.date,
    this.teachers = const [],
    this.timeInfo,
    this.actionButton,
    this.onTap,
  });

  /// 小节类型
  final LessonType lessonType;

  /// 所属课程名称
  final String courseName;

  /// 小节名称
  final String lessonName;

  /// 日期
  final String date;

  /// 授课教师列表（不区分教师角色，统一显示为"老师"）
  final List<TeacherInfoData> teachers;

  /// 时间信息（如：今天 19:00-20:00）
  final String? timeInfo;

  /// 操作按钮
  final Widget? actionButton;

  /// 点击回调（进入LessonDetail）
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = AppTheme.of(ref);

    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: theme.surface,
          borderRadius: BorderRadius.circular(AppDimensions.cardRadius),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 小节信息部分
            _buildLessonInfo(theme),

            if (teachers.isNotEmpty) ...[
              const SizedBox(height: 16),
              _buildTeacherSection(),
            ],

            // 底部操作栏（仅当有时间信息或操作按钮时显示）
            if (timeInfo != null || actionButton != null) ...[
              const SizedBox(height: 16),
              Divider(
                height: 1,
                thickness: 1,
                color: theme.divider,
              ),
              const SizedBox(height: 10),
              _buildActionBar(theme),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildLessonInfo(AppThemeExtension theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 小节类型标签 + 课程名 | 小节名
        Row(
          children: [
            LessonTypeTag(type: lessonType),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '$courseName | $lessonName',
                style: AppTypography.labelLarge.copyWith(
                  color: theme.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                ),
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
              ),
            ),
          ],
        ),

        const SizedBox(height: 8),

        // 日期
        Text(
          date,
          style: AppTypography.bodySmall.copyWith(
            color: theme.textSecondary,
            fontSize: 13,
          ),
        ),
      ],
    );
  }

  Widget _buildTeacherSection() {
    // 支持显示1-2位教师，超过2位只显示前2位
    final displayTeachers = teachers.take(2).toList();

    return Row(
      children: [
        for (int i = 0; i < displayTeachers.length; i++) ...[
          if (i > 0) const SizedBox(width: 10),
          Expanded(
            child: TeacherInfo(data: displayTeachers[i]),
          ),
        ],
      ],
    );
  }

  Widget _buildActionBar(AppThemeExtension theme) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        // 时间信息
        if (timeInfo != null)
          Text(
            timeInfo!,
            style: AppTypography.bodyMedium.copyWith(
              color: theme.textPrimary,
            ),
          )
        else
          const SizedBox.shrink(),

        // 操作按钮
        if (actionButton != null) actionButton!,
      ],
    );
  }
}
