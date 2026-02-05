import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/core.dart';
import '../../domain/entities/class_statistics.dart';
import 'learning_statistics_page.dart';
import 'student_lesson_detail_page.dart';

/// 班级学员统计 Provider
final classStudentsStatisticsProvider = FutureProvider.autoDispose
    .family<ClassStudentsStatistics, int>((ref, classId) async {
  final repository = ref.watch(learningStatisticsRepositoryProvider);
  return repository.getClassStudentsStatistics(classId: classId);
});

/// 班级学员统计页面
///
/// 基于 Figma 设计 (4864:14324)
///
/// 显示某个班级下所有学员的学习统计表格
class ClassStudentsStatisticsPage extends ConsumerWidget {
  const ClassStudentsStatisticsPage({
    super.key,
    required this.classId,
    required this.className,
  });

  final int classId;
  final String className;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = AppTheme.of(ref);
    final studentsStatistics =
        ref.watch(classStudentsStatisticsProvider(classId));

    return Scaffold(
      backgroundColor: theme.background,
      appBar: AppBar(
        title: Text(
          className,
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
      body: studentsStatistics.when(
        data: (data) => _buildContent(context, theme, data),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => _buildError(context, ref, theme, error),
      ),
    );
  }

  Widget _buildContent(
    BuildContext context,
    AppThemeExtension theme,
    ClassStudentsStatistics data,
  ) {
    if (data.students.isEmpty) {
      return _buildEmptyState(context, theme);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 表头
        _buildTableHeader(context, theme),
        // 学员列表卡片
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Container(
              decoration: BoxDecoration(
                color: theme.surface,
                borderRadius: BorderRadius.circular(16),
              ),
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                itemCount: data.students.length,
                separatorBuilder: (context, index) => Container(
                  height: 1,
                  color: theme.divider,
                ),
                itemBuilder: (context, index) {
                  final student = data.students[index];
                  return _buildStudentRow(context, theme, student, data);
                },
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  /// 表头：学员 | 录播课 | 图文课 | 完成度
  Widget _buildTableHeader(BuildContext context, AppThemeExtension theme) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
      child: Row(
        children: [
          // 学员列（头像+名字的宽度）
          SizedBox(
            width: 120,
            child: Text(
              l10n.learner,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w400,
                color: theme.textSecondary,
                height: 1.83,
              ),
            ),
          ),
          // 录播课
          Expanded(
            child: Text(
              l10n.lessonTypeVideo,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w400,
                color: theme.textSecondary,
                height: 1.83,
              ),
              textAlign: TextAlign.center,
            ),
          ),
          // 图文课
          Expanded(
            child: Text(
              l10n.lessonTypeText,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w400,
                color: theme.textSecondary,
                height: 1.83,
              ),
              textAlign: TextAlign.center,
            ),
          ),
          // 完成度
          Expanded(
            child: Text(
              l10n.completionRate,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w400,
                color: theme.textSecondary,
                height: 1.83,
              ),
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }

  /// 学员行
  Widget _buildStudentRow(
    BuildContext context,
    AppThemeExtension theme,
    StudentStatistics student,
    ClassStudentsStatistics data,
  ) {
    final l10n = AppLocalizations.of(context);
    // 颜色定义（来自 Figma）
    const overdueRed = Color(0xFFFD5D60);
    const completionGreen = Color(0xFF00B65E);

    // 从 typeProgress 获取录播课和图文课进度
    final videoProgress = student.videoProgress;
    final textProgress = student.textProgress;

    // 录播课数据
    final completedVideoLessons = videoProgress?.completedLessons ?? student.completedLessons;
    final totalVideoLessons = videoProgress?.totalLessons ?? data.totalLessons;

    // 图文课数据
    final completedTextLessons = textProgress?.completedLessons ?? 0;
    final totalTextLessons = textProgress?.totalLessons ?? 0;

    return GestureDetector(
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => StudentLessonDetailPage(
              classId: classId,
              userId: student.userId,
              studentName: student.nickname,
            ),
          ),
        );
      },
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            // 头像 + 名字区域（固定宽度）
            SizedBox(
              width: 120,
              child: Row(
                children: [
                  // 头像
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: theme.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: student.avatar != null && student.avatar!.isNotEmpty
                        ? ClipRRect(
                            borderRadius: BorderRadius.circular(22),
                            child: Image.network(
                              student.avatar!,
                              width: 44,
                              height: 44,
                              fit: BoxFit.cover,
                              errorBuilder: (context, error, stack) =>
                                  _buildAvatarPlaceholder(theme, student.nickname),
                            ),
                          )
                        : _buildAvatarPlaceholder(theme, student.nickname),
                  ),
                  const SizedBox(width: 8),
                  // 名字 + 逾期标签（上下排列）
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        // 名字
                        Text(
                          student.nickname,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                            color: theme.textPrimary,
                            height: 1.375,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        // 逾期标签（名字下方）
                        if (student.overdueCount > 0) ...[
                          const SizedBox(height: 2),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                            decoration: BoxDecoration(
                              color: overdueRed.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Text(
                              l10n.overdueCount(student.overdueCount),
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w400,
                                color: overdueRed,
                                height: 1.33,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            // 录播课进度（已完成数字黑色，总数灰色）
            Expanded(
              child: _buildProgressText(
                theme,
                completedVideoLessons,
                totalVideoLessons,
              ),
            ),
            // 图文课进度（已完成数字黑色，总数灰色）
            Expanded(
              child: _buildProgressText(
                theme,
                completedTextLessons,
                totalTextLessons,
              ),
            ),
            // 完成度
            Expanded(
              child: Text(
                '${student.completionRate.toStringAsFixed(0)}%',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: student.completionRate >= 60 ? completionGreen : overdueRed,
                  height: 1.57,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 构建进度文本（已完成数字黑色，总数灰色）
  Widget _buildProgressText(
    AppThemeExtension theme,
    int completed,
    int total,
  ) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '$completed',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w400,
            color: theme.textPrimary,
            height: 1.57,
          ),
        ),
        Text(
          '/$total',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w400,
            color: theme.textSecondary,
            height: 1.57,
          ),
        ),
      ],
    );
  }

  Widget _buildAvatarPlaceholder(AppThemeExtension theme, String nickname) {
    final initial = nickname.isNotEmpty ? nickname[0].toUpperCase() : '?';
    return Center(
      child: Text(
        initial,
        style: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w600,
          color: theme.primary,
        ),
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context, AppThemeExtension theme) {
    final l10n = AppLocalizations.of(context);
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.people_outline,
            size: 64,
            color: theme.textSecondary.withValues(alpha: 0.5),
          ),
          const SizedBox(height: 16),
          Text(
            l10n.noLearners,
            style: TextStyle(
              fontSize: 16,
              color: theme.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildError(
    BuildContext context,
    WidgetRef ref,
    AppThemeExtension theme,
    Object error,
  ) {
    final l10n = AppLocalizations.of(context);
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
            l10n.loadFailed,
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
              ref.invalidate(classStudentsStatisticsProvider(classId));
            },
            child: Text(l10n.retry),
          ),
        ],
      ),
    );
  }
}
