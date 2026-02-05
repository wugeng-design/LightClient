import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/core.dart' hide LessonType, ProgressStatus;
import '../../../home/presentation/pages/lesson_detail_page.dart';
import '../../domain/entities/class_statistics.dart';
import 'learning_statistics_page.dart';

/// 学员课节详情 Provider
final studentLessonDetailProvider = FutureProvider.autoDispose
    .family<StudentLessonDetail, ({int classId, int userId})>((ref, params) async {
  final repository = ref.watch(learningStatisticsRepositoryProvider);
  return repository.getStudentLessonDetail(
    classId: params.classId,
    userId: params.userId,
  );
});

/// 学员课节详情页面
///
/// 基于 Figma 设计 (4870:14989)
///
/// 功能：
/// - 学生自己查看：显示完整页面（进度统计卡片 + 逾期/未完成列表）
/// - 其他角色查看学员：只显示逾期/未完成列表
class StudentLessonDetailPage extends ConsumerWidget {
  const StudentLessonDetailPage({
    super.key,
    required this.classId,
    required this.userId,
    required this.studentName,
    this.isStudentSelf = false,
  });

  /// 班级 ID
  final int classId;

  /// 学员 ID
  final int userId;

  /// 学员名称
  final String studentName;

  /// 是否是学员自己查看
  final bool isStudentSelf;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = AppTheme.of(ref);
    final lessonDetail = ref.watch(
      studentLessonDetailProvider((classId: classId, userId: userId)),
    );

    return Scaffold(
      backgroundColor: theme.background,
      appBar: AppBar(
        title: Text(
          isStudentSelf ? AppLocalizations.of(context).myLearningStatistics : studentName,
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w500,
            color: theme.textPrimary,
          ),
        ),
        backgroundColor: theme.surface,
        foregroundColor: theme.textPrimary,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios, size: 20),
          onPressed: () => Navigator.of(context).pop(),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(
            height: 1,
            color: theme.divider,
          ),
        ),
      ),
      body: lessonDetail.when(
        data: (data) => _buildContent(context, theme, data),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => _buildError(context, ref, theme, error),
      ),
    );
  }

  Widget _buildContent(
    BuildContext context,
    AppThemeExtension theme,
    StudentLessonDetail data,
  ) {
    // 分类课节
    final overdueLessons = data.lessons.where((l) => l.isOverdue).toList();
    final incompleteLessons = data.lessons
        .where((l) => l.status != ProgressStatus.completed && !l.isOverdue)
        .toList();

    // 按课节类型统计（用于顶部卡片）
    final videoLessons = data.lessons.where(
      (l) => l.lessonType == LessonType.video,
    );
    final videoCompleted = videoLessons.where(
      (l) => l.status == ProgressStatus.completed,
    ).length;
    final videoTotal = videoLessons.length;

    final textLessons = data.lessons.where(
      (l) => l.lessonType == LessonType.text,
    );
    final textCompleted = textLessons.where(
      (l) => l.status == ProgressStatus.completed,
    ).length;
    final textTotal = textLessons.length;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 学生自己查看时显示进度统计卡片
          if (isStudentSelf) ...[
            _buildProgressCards(
              context,
              theme,
              videoCompleted: videoCompleted,
              videoTotal: videoTotal,
              textCompleted: textCompleted,
              textTotal: textTotal,
            ),
            const SizedBox(height: 16),
          ],

          // 已逾期课程
          if (overdueLessons.isNotEmpty) ...[
            _buildLessonSection(
              context,
              theme,
              title: AppLocalizations.of(context).overdueLessons,
              count: overdueLessons.length,
              isOverdue: true,
              lessons: overdueLessons,
            ),
            const SizedBox(height: 16),
          ],

          // 未完成课程
          if (incompleteLessons.isNotEmpty)
            _buildLessonSection(
              context,
              theme,
              title: AppLocalizations.of(context).incompleteLessons,
              count: incompleteLessons.length,
              isOverdue: false,
              lessons: incompleteLessons,
            ),

          // 如果没有逾期和未完成课程
          if (overdueLessons.isEmpty && incompleteLessons.isEmpty)
            _buildEmptyState(theme),
        ],
      ),
    );
  }

  /// 进度统计卡片（录播课 + 图文课）
  Widget _buildProgressCards(
    BuildContext context,
    AppThemeExtension theme, {
    required int videoCompleted,
    required int videoTotal,
    required int textCompleted,
    required int textTotal,
  }) {
    final l10n = AppLocalizations.of(context);
    return Row(
      children: [
        // 录播课卡片
        Expanded(
          child: _buildProgressCard(
            context,
            theme,
            title: l10n.lessonTypeVideo,
            completed: videoCompleted,
            total: videoTotal,
            iconColor: const Color(0xFF166FFF),
            progressColor: const Color(0xFF166FFF),
          ),
        ),
        const SizedBox(width: 16),
        // 图文课卡片
        Expanded(
          child: _buildProgressCard(
            context,
            theme,
            title: l10n.lessonTypeText,
            completed: textCompleted,
            total: textTotal,
            iconColor: const Color(0xFF00B65E),
            progressColor: const Color(0xFF00B65E),
          ),
        ),
      ],
    );
  }

  /// 单个进度卡片
  Widget _buildProgressCard(
    BuildContext context,
    AppThemeExtension theme, {
    required String title,
    required int completed,
    required int total,
    required Color iconColor,
    required Color progressColor,
  }) {
    final l10n = AppLocalizations.of(context);
    final progress = total > 0 ? completed / total : 0.0;
    final percentage = (progress * 100).toInt();
    final isVideoLesson = title == l10n.lessonTypeVideo;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 图标
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Icon(
              isVideoLesson ? Icons.play_circle_outline : Icons.article_outlined,
              size: 14,
              color: iconColor,
            ),
          ),
          const SizedBox(height: 8),
          // 标题
          Text(
            title,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w400,
              color: theme.textPrimary,
              height: 1.57,
            ),
          ),
          const SizedBox(height: 8),
          // 数字
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '$completed',
                style: TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.w500,
                  color: theme.textPrimary,
                  height: 0.6875,
                ),
              ),
              const SizedBox(width: 2),
              Text(
                '/$total',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w400,
                  color: theme.textSecondary,
                  height: 1.83,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // 进度条
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progress,
              backgroundColor: const Color(0xFFEBF0FB),
              valueColor: AlwaysStoppedAnimation<Color>(progressColor),
              minHeight: 8,
            ),
          ),
          const SizedBox(height: 8),
          // 完成百分比
          Text(
            l10n.completedPercent(percentage),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w400,
              color: progressColor,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  /// 课程列表区块
  Widget _buildLessonSection(
    BuildContext context,
    AppThemeExtension theme, {
    required String title,
    required int count,
    required bool isOverdue,
    required List<LessonDetail> lessons,
  }) {
    final badgeColor = isOverdue ? const Color(0xFFFD5D60) : const Color(0xFF166FFF);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 标题行
        Row(
          children: [
            Text(
              title,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w400,
                color: theme.textSecondary,
                height: 1.57,
              ),
            ),
            const SizedBox(width: 8),
            // 数量徽章
            Container(
              constraints: const BoxConstraints(minWidth: 18),
              height: 16,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(
                color: badgeColor,
                borderRadius: BorderRadius.circular(30),
              ),
              child: Center(
                child: Text(
                  '$count',
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                    height: 1,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        // 课程列表卡片
        Container(
          decoration: BoxDecoration(
            color: theme.surface,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            children: [
              for (int i = 0; i < lessons.length; i++) ...[
                _buildLessonItem(context, theme, lessons[i], isOverdue),
                if (i < lessons.length - 1)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Container(
                      height: 1,
                      color: theme.divider,
                    ),
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  /// 课程列表项
  Widget _buildLessonItem(
    BuildContext context,
    AppThemeExtension theme,
    LessonDetail lesson,
    bool showOverdueBadge,
  ) {
    // 课节类型颜色
    final isVideoLesson = lesson.lessonType == LessonType.video ||
        lesson.lessonType == LessonType.live;
    final iconBgColor = isVideoLesson
        ? const Color(0xFF166FFF).withValues(alpha: 0.1)
        : const Color(0xFF00B65E).withValues(alpha: 0.1);
    final iconColor = isVideoLesson
        ? const Color(0xFF166FFF)
        : const Color(0xFF00B65E);

    // 格式化截止时间
    final l10n = AppLocalizations.of(context);
    String deadlineText = '';
    if (lesson.endTime != null && lesson.endTime! > 0) {
      final deadline = DateTime.fromMillisecondsSinceEpoch(lesson.endTime!);
      deadlineText = l10n.deadlineAt(_formatDateTime(deadline));
    }

    return Stack(
      children: [
        // 主内容
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              // 课节类型图标
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: iconBgColor,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  isVideoLesson ? Icons.play_circle_outline : Icons.article_outlined,
                  size: 24,
                  color: iconColor,
                ),
              ),
              const SizedBox(width: 11),
              // 课节信息
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      lesson.lessonName,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                        color: theme.textPrimary,
                        height: 1.375,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (deadlineText.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        deadlineText,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w400,
                          color: theme.textSecondary,
                          height: 1.5,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              // 去学习按钮（仅学员自己查看时显示）
              if (isStudentSelf)
                GestureDetector(
                  onTap: () {
                    // 跳转到课节详情页
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => LessonDetailPage(
                          lessonId: lesson.lessonId,
                          initialName: lesson.lessonName,
                        ),
                      ),
                    );
                  },
                  child: Container(
                    width: 60,
                    height: 30,
                    decoration: BoxDecoration(
                      color: const Color(0xFF166FFF),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Center(
                      child: Text(
                        l10n.lessonActionStudy,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        // 已逾期标签
        if (showOverdueBadge && lesson.isOverdue)
          Positioned(
            left: 0,
            top: 0,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              height: 18,
              decoration: const BoxDecoration(
                color: Color(0xFFFFEFF0),
                borderRadius: BorderRadius.only(
                  bottomRight: Radius.circular(12),
                ),
              ),
              child: Center(
                child: Text(
                  l10n.overdueTag,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w400,
                    color: Color(0xFFFD5D60),
                    height: 2.2,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  String _formatDateTime(DateTime dateTime) {
    return '${dateTime.year}-${dateTime.month.toString().padLeft(2, '0')}-${dateTime.day.toString().padLeft(2, '0')} '
        '${dateTime.hour.toString().padLeft(2, '0')}:${dateTime.minute.toString().padLeft(2, '0')}:${dateTime.second.toString().padLeft(2, '0')}';
  }

  Widget _buildEmptyState(AppThemeExtension theme) {
    return Container(
      padding: const EdgeInsets.all(32),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.check_circle_outline,
              size: 64,
              color: const Color(0xFF00B65E).withValues(alpha: 0.5),
            ),
            const SizedBox(height: 16),
            Text(
              '太棒了！没有逾期或未完成的课程',
              style: TextStyle(
                fontSize: 16,
                color: theme.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildError(
    BuildContext context,
    WidgetRef ref,
    AppThemeExtension theme,
    Object error,
  ) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.error_outline,
            size: 64,
            color: theme.textSecondary.withValues(alpha: 0.5),
          ),
          const SizedBox(height: 16),
          Text(
            '加载失败',
            style: TextStyle(
              fontSize: 16,
              color: theme.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Text(
              error.toString(),
              style: TextStyle(
                fontSize: 14,
                color: theme.textSecondary.withValues(alpha: 0.7),
              ),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 24),
          ElevatedButton(
            onPressed: () {
              ref.invalidate(
                studentLessonDetailProvider((classId: classId, userId: userId)),
              );
            },
            child: const Text('重试'),
          ),
        ],
      ),
    );
  }
}
