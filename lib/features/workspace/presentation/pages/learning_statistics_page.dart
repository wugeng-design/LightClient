import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/core.dart';
import '../../data/repositories/learning_statistics_repository_impl.dart';
import '../../domain/entities/class_statistics.dart';
import '../../domain/repositories/learning_statistics_repository.dart';
import 'class_students_statistics_page.dart';

/// 学习统计 Repository Provider
final learningStatisticsRepositoryProvider =
    Provider<LearningStatisticsRepository>((ref) {
  final dio = ref.watch(dioProvider);
  return LearningStatisticsRepositoryImpl(dio);
});

/// 班级统计列表 Provider
final classStatisticsProvider =
    FutureProvider.autoDispose<List<ClassStatistics>>((ref) async {
  final repository = ref.watch(learningStatisticsRepositoryProvider);
  return repository.getClassStatistics();
});

/// 学习统计页面
///
/// 基于 Figma 设计 (4864:14808)
///
/// 功能：
/// - 显示老师任教的班级列表
/// - 点击班级进入学员统计详情
class LearningStatisticsPage extends ConsumerWidget {
  const LearningStatisticsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = AppTheme.of(ref);
    final l10n = AppLocalizations.of(context);
    final classStatistics = ref.watch(classStatisticsProvider);

    return Scaffold(
      backgroundColor: theme.background,
      appBar: AppBar(
        title: Text(
          l10n.workspaceLearningStats,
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
      body: classStatistics.when(
        data: (classes) => _buildContent(context, theme, l10n, classes),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => _buildError(context, ref, theme, l10n, error),
      ),
    );
  }

  Widget _buildContent(
    BuildContext context,
    AppThemeExtension theme,
    AppLocalizations l10n,
    List<ClassStatistics> classes,
  ) {
    if (classes.isEmpty) {
      return _buildEmptyState(theme, l10n);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 副标题
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
          child: Text(
            l10n.showingClassesYouTeach,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w400,
              color: theme.textSecondary,
            ),
          ),
        ),
        // 班级列表卡片
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Container(
              decoration: BoxDecoration(
                color: theme.surface,
                borderRadius: BorderRadius.circular(16),
              ),
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: classes.length,
                itemBuilder: (context, index) {
                  final classItem = classes[index];
                  return _buildClassItem(context, theme, classItem);
                },
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _buildClassItem(
    BuildContext context,
    AppThemeExtension theme,
    ClassStatistics classItem,
  ) {
    return GestureDetector(
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => ClassStudentsStatisticsPage(
              classId: classItem.classId,
              className: classItem.className,
            ),
          ),
        );
      },
      behavior: HitTestBehavior.opaque,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Row(
              children: [
                // 班级名称
                Expanded(
                  child: Text(
                    classItem.className,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: theme.textPrimary,
                    ),
                  ),
                ),
                // 右箭头
                Icon(
                  Icons.chevron_right,
                  size: 18,
                  color: theme.textSecondary,
                ),
              ],
            ),
          ),
          // 底部分割线
          Container(
            height: 1,
            color: theme.divider,
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(AppThemeExtension theme, AppLocalizations l10n) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.school_outlined,
            size: 64,
            color: theme.textSecondary.withValues(alpha: 0.5),
          ),
          const SizedBox(height: 16),
          Text(
            l10n.noClasses,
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
    AppLocalizations l10n,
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
            l10n.loadFailed,
            style: TextStyle(
              fontSize: 16,
              color: theme.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            error.toString(),
            style: TextStyle(
              fontSize: 14,
              color: theme.textSecondary.withValues(alpha: 0.7),
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
          ElevatedButton(
            onPressed: () {
              ref.invalidate(classStatisticsProvider);
            },
            child: Text(l10n.retry),
          ),
        ],
      ),
    );
  }
}
