import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../../core/core.dart';
import '../../../../../shared/domain/enums/enums.dart' as domain;
import '../../pages/lesson_detail_page.dart';

/// 课节列表项组件
class CourseLessonItem extends StatelessWidget {
  const CourseLessonItem({
    super.key,
    required this.lesson,
    required this.theme,
    required this.l10n,
  });

  final Lesson lesson;
  final AppThemeExtension theme;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: InkWell(
        onTap: () => _navigateToLessonDetail(context),
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: theme.surface,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              // 左侧：类型标签和内容
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 类型标签 + 课节名称（同一行）
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _LessonTypeTag(
                          type: lesson.lessonType,
                          theme: theme,
                          l10n: l10n,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            lesson.name,
                            style: AppTypography.bodyMedium.copyWith(
                              color: theme.textPrimary,
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                              height: 1.3,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),

                    // 时间信息
                    if (lesson.startTime > 0)
                      Text(
                        _formatLessonTime(),
                        style: AppTypography.bodySmall.copyWith(
                          color: theme.textSecondary,
                          height: 1.2,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 12),

              // 右侧：操作按钮/状态文本
              _LessonAction(
                lesson: lesson,
                theme: theme,
                l10n: l10n,
                onTap: () => _navigateToLessonDetail(context),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _navigateToLessonDetail(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => LessonDetailPage.fromLesson(lesson: lesson),
      ),
    );
  }

  String _formatLessonTime() {
    final startTimestamp = lesson.startTime;
    if (startTimestamp == 0) return '';

    final start = DateTime.fromMillisecondsSinceEpoch(startTimestamp * 1000);
    final dateFormat = DateFormat('yyyy年M月d日');
    final weekdayStr = _getWeekdayString(start.weekday);

    // 只有直播课和讨论课显示时间，其他类型只显示日期+周几
    final showTime = lesson.lessonType == domain.LessonType.live ||
        lesson.lessonType == domain.LessonType.discussion;

    final endTimestamp = lesson.endTime;
    if (endTimestamp == 0) {
      // 只有开始时间
      if (showTime) {
        return '${dateFormat.format(start)} $weekdayStr ${DateFormat('HH:mm').format(start)}';
      }
      return '${dateFormat.format(start)} $weekdayStr';
    }

    final end = DateTime.fromMillisecondsSinceEpoch(endTimestamp * 1000);
    final isSameDay = start.year == end.year &&
        start.month == end.month &&
        start.day == end.day;

    if (isSameDay) {
      if (showTime) {
        // 直播/讨论同一天：2025年9月1日 周一 9:00-12:00
        return '${dateFormat.format(start)} $weekdayStr ${DateFormat('HH:mm').format(start)}-${DateFormat('HH:mm').format(end)}';
      }
      // 其他类型：2025年9月1日 周一
      return '${dateFormat.format(start)} $weekdayStr';
    } else {
      // 跨天：2025年9月1日 - 2025年10月1日
      return '${dateFormat.format(start)} – ${dateFormat.format(end)}';
    }
  }

  String _getWeekdayString(int weekday) {
    final weekdays = [
      l10n.weekdayMonday,
      l10n.weekdayTuesday,
      l10n.weekdayWednesday,
      l10n.weekdayThursday,
      l10n.weekdayFriday,
      l10n.weekdaySaturday,
      l10n.weekdaySunday,
    ];
    return weekdays[weekday - 1];
  }
}

/// 课节类型标签组件
class _LessonTypeTag extends StatelessWidget {
  const _LessonTypeTag({
    required this.type,
    required this.theme,
    required this.l10n,
  });

  final domain.LessonType type;
  final AppThemeExtension theme;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    final (text, bgColor) = _getTypeStyle();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: bgColor.withValues(alpha: 0.6),
        borderRadius: const BorderRadius.only(
          topRight: Radius.circular(6),
          bottomLeft: Radius.circular(6),
        ),
      ),
      child: Text(
        text,
        style: AppTypography.labelSmall.copyWith(
          color: Colors.white,
          fontSize: 11,
          height: 1.2,
        ),
      ),
    );
  }

  (String, Color) _getTypeStyle() {
    switch (type) {
      case domain.LessonType.live:
        return (l10n.lessonTypeLive, theme.courseLive);
      case domain.LessonType.video:
        return (l10n.lessonTypeVideo, theme.courseRecorded);
      case domain.LessonType.text:
        return (l10n.lessonTypeText, theme.courseArticle);
      case domain.LessonType.discussion:
        return (l10n.lessonTypeDiscussion, theme.courseDiscussion);
      case domain.LessonType.assignment:
        return (l10n.lessonTypeAssignment, theme.courseAssignment);
    }
  }
}

/// 课节操作按钮组件
///
/// 按钮规则：
/// - 教师/管理员：不显示按钮
/// - 学生：
///   - 讨论课：显示 "参与讨论"
///   - 直播课：显示 "进入直播"
///   - 作业课：显示 "交作业"
///   - 录播课/图文课：显示 "学习"
class _LessonAction extends ConsumerWidget {
  const _LessonAction({
    required this.lesson,
    required this.theme,
    required this.l10n,
    required this.onTap,
  });

  final Lesson lesson;
  final AppThemeExtension theme;
  final AppLocalizations l10n;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);

    // 教师、大使或管理员不显示操作按钮
    final isTeacherOrAdmin =
        (user?.isTeacher ?? false) || (user?.isAdmin ?? false) || (user?.isSeniorTeacher ?? false);
    if (isTeacherOrAdmin) {
      return const SizedBox.shrink();
    }

    final buttonText = _getButtonText();
    return _buildActionButton(buttonText, theme.primary);
  }

  String _getButtonText() {
    switch (lesson.lessonType) {
      case domain.LessonType.live:
        return l10n.lessonActionEnterLive;
      case domain.LessonType.discussion:
        return l10n.lessonActionJoinDiscussion;
      case domain.LessonType.assignment:
        return l10n.submitAssignment;
      case domain.LessonType.video:
      case domain.LessonType.text:
        return l10n.lessonActionLearn;
    }
  }

  Widget _buildActionButton(String text, Color color) {
    return ElevatedButton(
      onPressed: onTap,
      style: ElevatedButton.styleFrom(
        backgroundColor: color,
        foregroundColor: Colors.white,
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
      ),
      child: Text(
        text,
        style: AppTypography.bodySmall.copyWith(
          color: Colors.white,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}
