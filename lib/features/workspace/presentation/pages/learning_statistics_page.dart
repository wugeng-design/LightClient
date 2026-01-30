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
    final classStatistics = ref.watch(classStatisticsProvider);

    return Scaffold(
      backgroundColor: theme.background,
      appBar: AppBar(
        title: Text(
          '学习统计',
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
        data: (classes) => _buildContent(context, theme, classes),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => _buildError(context, ref, theme, error),
      ),
    );
  }

  Widget _buildContent(
    BuildContext context,
    AppThemeExtension theme,
    List<ClassStatistics> classes,
  ) {
    if (classes.isEmpty) {
      return _buildEmptyState(theme);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 副标题
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
          child: Text(
            '以下显示您任教的班级',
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
              child: ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: classes.length,
                separatorBuilder: (context, index) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Container(
                    height: 1,
                    color: theme.divider,
                  ),
                ),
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
      child: Row(
        children: [
          // 班级信息
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 班级名称
                Text(
                  classItem.className,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    color: theme.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                // 课程名称 · 人数
                Row(
                  children: [
                    if (classItem.courseName != null) ...[
                      Flexible(
                        child: Text(
                          classItem.courseName!,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w400,
                            color: theme.textSecondary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(
                        ' · ',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w400,
                          color: theme.textSecondary,
                        ),
                      ),
                    ],
                    Text(
                      '${classItem.totalStudents}人',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w400,
                        color: theme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ],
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
    );
  }

  Widget _buildEmptyState(AppThemeExtension theme) {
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
            '暂无任教班级',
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
            child: const Text('重试'),
          ),
        ],
      ),
    );
  }
}
