import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/core.dart';

/// 课节列表组件
///
/// 可复用的课节列表展示组件，显示课节名称、时间、类型等信息
///
/// Note: 使用共享的 Lesson 实体替代之前未定义的 TeachingLesson
class LessonListWidget extends StatelessWidget {
  const LessonListWidget({
    super.key,
    required this.lessons,
    required this.theme,
    this.onLessonTap,
  });

  final List<Lesson> lessons;
  final AppThemeExtension theme;
  final void Function(Lesson lesson)? onLessonTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (lessons.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            l10n.noLessons,
            style: TextStyle(
              fontSize: 14,
              color: theme.textSecondary,
            ),
          ),
        ),
      );
    }

    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: lessons.length,
      separatorBuilder: (context, index) => Divider(
        height: 1,
        color: theme.border,
        indent: 12,
        endIndent: 12,
      ),
      itemBuilder: (context, index) {
        final lesson = lessons[index];
        final isFirst = index == 0;
        final isLast = index == lessons.length - 1;
        return _buildLessonItem(context, lesson, isFirst: isFirst, isLast: isLast);
      },
    );
  }

  Widget _buildLessonItem(
    BuildContext context,
    Lesson lesson, {
    required bool isFirst,
    required bool isLast,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: theme.surface,
        borderRadius: BorderRadius.only(
          topLeft: isFirst ? const Radius.circular(8) : Radius.zero,
          topRight: isFirst ? const Radius.circular(8) : Radius.zero,
          bottomLeft: isLast ? const Radius.circular(8) : Radius.zero,
          bottomRight: isLast ? const Radius.circular(8) : Radius.zero,
        ),
      ),
      child: InkWell(
        onTap: onLessonTap != null ? () => onLessonTap!(lesson) : null,
        borderRadius: BorderRadius.only(
          topLeft: isFirst ? const Radius.circular(8) : Radius.zero,
          topRight: isFirst ? const Radius.circular(8) : Radius.zero,
          bottomLeft: isLast ? const Radius.circular(8) : Radius.zero,
          bottomRight: isLast ? const Radius.circular(8) : Radius.zero,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Row(
            children: [
              // 课节类型图标
              _buildTypeIcon(lesson.lessonType),
              const SizedBox(width: 12),
              // 课节信息
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 课节名称
                    Text(
                      lesson.name,
                      style: AppTypography.bodyMedium.copyWith(
                        color: theme.textPrimary,
                        fontWeight: FontWeight.w500,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    // 时间信息
                    Text(
                      _formatTime(lesson.startTime, lesson.endTime),
                      style: AppTypography.bodySmall.copyWith(
                        color: theme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              // 状态标签
              _buildStatusTag(context, lesson.status),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTypeIcon(LessonType lessonType) {
    IconData icon;
    Color color;

    switch (lessonType) {
      case LessonType.video: // 录播课
        icon = Icons.play_circle_outline;
        color = const Color(0xFF1890FF);
      case LessonType.text: // 图文课
        icon = Icons.article_outlined;
        color = const Color(0xFF52C41A);
      case LessonType.live: // 直播课
        icon = Icons.videocam_outlined;
        color = const Color(0xFFFA541C);
      case LessonType.discussion: // 讨论课
        icon = Icons.forum_outlined;
        color = const Color(0xFF722ED1);
      case LessonType.assignment: // 作业
        icon = Icons.assignment_outlined;
        color = const Color(0xFFFAAD14);
    }

    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(icon, color: color, size: 20),
    );
  }

  Widget _buildStatusTag(BuildContext context, LessonStatus status) {
    final l10n = AppLocalizations.of(context);
    final String label;
    final Color color;

    switch (status) {
      case LessonStatus.notStarted: // 未开始
        label = l10n.lessonStatusNotStarted;
        color = const Color(0xFFFAAD14);
      case LessonStatus.ongoing: // 进行中
        label = l10n.lessonStatusInProgress;
        color = const Color(0xFF1890FF);
      case LessonStatus.completed: // 已结束
        label = l10n.lessonStatusEnded;
        color = const Color(0xFF8C8C8C);
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          color: color,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }

  String _formatTime(int startTime, int endTime) {
    final start = DateTime.fromMillisecondsSinceEpoch(startTime * 1000);
    final end = DateTime.fromMillisecondsSinceEpoch(endTime * 1000);
    final dateFormat = DateFormat('MM/dd HH:mm');
    final timeFormat = DateFormat('HH:mm');

    // 同一天显示：MM/dd HH:mm - HH:mm
    if (start.day == end.day && start.month == end.month) {
      return '${dateFormat.format(start)} - ${timeFormat.format(end)}';
    }
    // 不同天显示：MM/dd HH:mm - MM/dd HH:mm
    return '${dateFormat.format(start)} - ${dateFormat.format(end)}';
  }
}
