import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../../core/core.dart';
import '../../../../../shared/widgets/content/html_content_widget.dart';

/// 课程详情卡片
class LessonDetailCard extends StatelessWidget {
  const LessonDetailCard({
    super.key,
    required this.detail,
    required this.theme,
    required this.l10n,
  });

  final Lesson detail;
  final AppThemeExtension theme;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.surface,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 标签 + 标题行
          Row(
            children: [
              LessonTypeTag(type: detail.lessonType, theme: theme, l10n: l10n),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  detail.name,
                  style: AppTypography.labelLarge.copyWith(
                    color: theme.textPrimary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // 时间范围
          Text(
            _formatTimeRange(),
            style: AppTypography.bodySmall.copyWith(
              color: theme.textSecondary,
              height: 1.2,
            ),
          ),
          const SizedBox(height: 16),

          // 分割线
          Divider(height: 1, color: theme.border),
          const SizedBox(height: 16),

          // 课程信息（两列布局）
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _buildInfoField(
                  label: l10n.courseName,
                  value: detail.displayCourseName,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _buildInfoField(
                  label: l10n.relatedChapter,
                  value: detail.displayChapterName,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // 录播视频（仅录播课显示）
          if (detail.lessonType == LessonType.video) ...[
            _buildInfoField(label: l10n.recordedVideo, value: '${detail.name}.mp4'),
            const SizedBox(height: 16),
          ],

          // 课程内容 (富文本显示)
          if (detail.content != null && detail.content!.isNotEmpty) ...[
            Text(
              l10n.courseContent,
              style: AppTypography.bodySmall.copyWith(
                color: theme.textSecondary,
                height: 1.2,
              ),
            ),
            const SizedBox(height: 6),
            HtmlContentWidget(content: detail.content!),
            const SizedBox(height: 16),
          ],

          // 教师信息（两列布局：大使 + 教师，不显示助教）
          // 图文课和作业课移动端不展示大使
          Builder(
            builder: (context) {
              final showSeniorTeacher =
                  detail.lessonType != LessonType.text &&
                  detail.lessonType != LessonType.assignment;
              final seniorTeacher = showSeniorTeacher
                  ? detail.seniorTeacher
                  : null;
              final teacher = detail.teacher;
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (seniorTeacher != null)
                    Expanded(
                      child: _buildInfoField(
                        label: l10n.lessonRoleSeniorTeacher,
                        value: seniorTeacher.nickname,
                      ),
                    ),
                  if (seniorTeacher != null && teacher != null)
                    const SizedBox(width: 16),
                  if (teacher != null)
                    Expanded(
                      child: _buildInfoField(
                        label: l10n.lessonRoleTeacher,
                        value: teacher.nickname,
                      ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 16),

          // 教学备注
          _buildInfoField(label: l10n.teachingNotes, value: detail.remark ?? ''),
        ],
      ),
    );
  }

  /// 信息字段
  Widget _buildInfoField({
    required String label,
    required String value,
    bool multiline = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AppTypography.bodySmall.copyWith(
            color: theme.textSecondary,
            height: 1.2,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          value,
          style: AppTypography.bodyMedium.copyWith(
            color: theme.textPrimary,
            height: multiline ? 1.5 : 1.2,
          ),
        ),
      ],
    );
  }

  /// 格式化时间范围
  ///
  /// 直播课和讨论课显示: "今天 19:00-20:00" 或 "9月1日 周一 19:00-20:00"
  /// 其他类型只显示日期
  String _formatTimeRange() {
    final start = DateTime.fromMillisecondsSinceEpoch(detail.startTime * 1000);
    final end = DateTime.fromMillisecondsSinceEpoch(detail.endTime * 1000);

    // 只有讨论课和直播课显示时间
    final showTime =
        detail.lessonType == LessonType.discussion ||
        detail.lessonType == LessonType.live;

    final isSameDay =
        start.year == end.year &&
        start.month == end.month &&
        start.day == end.day;

    if (isSameDay) {
      if (showTime) {
        // 讨论/直播：今天 19:00-20:00 或 9月1日 周一 19:00-20:00
        final dateStr = _formatRelativeDate(start);
        final timeRange =
            '${DateFormat('HH:mm').format(start)}-${DateFormat('HH:mm').format(end)}';
        return '$dateStr $timeRange';
      }
      // 其他类型：2025年9月1日
      return DateFormat('yyyy年M月d日').format(start);
    } else {
      // 跨天：2025年9月1日 - 2025年10月1日
      final dateFormat = DateFormat('yyyy年M月d日');
      return '${dateFormat.format(start)} - ${dateFormat.format(end)}';
    }
  }

  /// 格式化相对日期
  ///
  /// 今天 → "今天"
  /// 明天 → "明天"
  /// 其他 → "9月1日 周一"
  String _formatRelativeDate(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final targetDay = DateTime(date.year, date.month, date.day);
    final difference = targetDay.difference(today).inDays;

    if (difference == 0) {
      return l10n.today;
    } else if (difference == 1) {
      return l10n.tomorrow;
    } else {
      // 9月1日 周一
      final weekdays = [
        l10n.weekdayMonday,
        l10n.weekdayTuesday,
        l10n.weekdayWednesday,
        l10n.weekdayThursday,
        l10n.weekdayFriday,
        l10n.weekdaySaturday,
        l10n.weekdaySunday,
      ];
      final weekday = weekdays[date.weekday - 1];
      return l10n.monthDayWeekday(date.month, date.day, weekday);
    }
  }
}

/// 课程类型标签
class LessonTypeTag extends StatelessWidget {
  const LessonTypeTag({
    super.key,
    required this.type,
    required this.theme,
    required this.l10n,
  });

  final LessonType type;
  final AppThemeExtension theme;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    final (bgColor, text) = _getTypeStyle();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: const BorderRadius.only(
          topRight: Radius.circular(6),
          bottomLeft: Radius.circular(6),
        ),
      ),
      child: Text(
        text,
        style: AppTypography.labelSmall.copyWith(
          color: Colors.white,
          height: 1.0,
        ),
      ),
    );
  }

  (Color, String) _getTypeStyle() {
    switch (type) {
      case LessonType.live:
        return (theme.courseLive, l10n.lessonTypeLive);
      case LessonType.video:
        return (theme.courseRecorded, l10n.lessonTypeVideo);
      case LessonType.text:
        return (theme.courseArticle, l10n.lessonTypeText);
      case LessonType.assignment:
        return (theme.courseAssignment, l10n.lessonTypeAssignment);
      case LessonType.discussion:
        return (theme.courseDiscussion, l10n.lessonTypeDiscussion);
    }
  }
}
