import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../../core/core.dart';
import '../../../../../shared/domain/enums/enums.dart' as domain;
import '../../../../../shared/utils/lesson_action_utils.dart';
import '../../pages/lesson_detail_page.dart';

/// 课节列表项组件
class CourseLessonItem extends ConsumerWidget {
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
  Widget build(BuildContext context, WidgetRef ref) {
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
                    // 类型标签
                    _LessonTypeTag(
                      type: lesson.lessonType,
                      theme: theme,
                      l10n: l10n,
                    ),
                    const SizedBox(height: 8),

                    // 课节名称
                    Text(
                      lesson.name,
                      style: AppTypography.bodyMedium.copyWith(
                        color: theme.textPrimary,
                        height: 1.3,
                      ),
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

    // 只有讨论课和直播课显示时间，其他类型只显示日期
    final showTime = lesson.lessonType == domain.LessonType.discussion ||
        lesson.lessonType == domain.LessonType.live;

    final endTimestamp = lesson.endTime;
    if (endTimestamp == 0) {
      // 只有开始时间
      if (showTime) {
        return '${dateFormat.format(start)} ${DateFormat('HH:mm').format(start)}';
      }
      return dateFormat.format(start);
    }

    final end = DateTime.fromMillisecondsSinceEpoch(endTimestamp * 1000);
    final isSameDay = start.year == end.year &&
        start.month == end.month &&
        start.day == end.day;

    if (isSameDay) {
      if (showTime) {
        // 讨论/直播：2025年9月1日 9:00-12:00
        return '${dateFormat.format(start)} ${DateFormat('HH:mm').format(start)}-${DateFormat('HH:mm').format(end)}';
      }
      // 其他类型：2025年9月1日
      return dateFormat.format(start);
    } else {
      // 跨天：2025年9月1日 - 2025年10月1日
      return '${dateFormat.format(start)} – ${dateFormat.format(end)}';
    }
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

/// 课节操作按钮/文本组件
///
/// 按钮规则：
/// - 讨论课：显示 "参与讨论"
/// - 直播课：显示 "进入直播"（当前可进入时为按钮）
/// - 作业课（学员）：显示 "交作业"
/// - 录播课/图文课（学员）：显示 "去学习"
/// - 老师/大使看录播课/图文课/作业课：显示灰色 "去学习" 文字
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
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;

    // 如果没有时间信息，使用默认配置
    final lessonStartTime = lesson.startTime;
    if (lessonStartTime == 0) {
      return _buildWithConfig(
        LessonActionUtils.getLessonListConfig(
          lessonType: lesson.lessonType,
          user: user,
          l10n: l10n,
          isCurrentlyAvailable: true,
        ),
      );
    }

    final startTime = lessonStartTime;
    final endTime = lesson.endTime > 0 ? lesson.endTime : startTime;

    // 已过期（结束时间已过）
    if (now > endTime) {
      return _buildActionText(l10n.lessonActionExpired, theme.textSecondary);
    }

    // 未开始（显示开始日期）
    if (now < startTime) {
      final startDate = DateTime.fromMillisecondsSinceEpoch(startTime * 1000);
      final dateStr = DateFormat('M月d日').format(startDate);
      return _buildActionText(
        l10n.formatAvailableDate(dateStr),
        theme.textSecondary,
        multiLine: true,
      );
    }

    // 可以进入（已开始但未结束）
    final config = LessonActionUtils.getLessonListConfig(
      lessonType: lesson.lessonType,
      user: user,
      l10n: l10n,
      isCurrentlyAvailable: true,
    );

    return _buildWithConfig(config);
  }

  Widget _buildWithConfig(LessonActionConfig config) {
    if (!config.showButton || config.buttonText == null) {
      return const SizedBox.shrink();
    }

    if (config.isPrimaryButton) {
      return _buildActionButton(config.buttonText!, theme.primary);
    } else {
      return _buildActionText(config.buttonText!, theme.textSecondary);
    }
  }

  Widget _buildActionText(String text, Color color, {bool multiLine = false}) {
    return Text(
      text,
      style: AppTypography.bodySmall.copyWith(
        color: color,
        height: 1.2,
      ),
      textAlign: TextAlign.right,
      maxLines: multiLine ? 2 : 1,
    );
  }

  Widget _buildActionButton(String text, Color color) {
    return ElevatedButton(
      onPressed: onTap,
      style: ElevatedButton.styleFrom(
        backgroundColor: color,
        foregroundColor: Colors.white,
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
