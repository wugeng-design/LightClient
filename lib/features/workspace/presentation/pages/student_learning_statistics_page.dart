import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/core.dart';
import '../../../../shared/di/shared_dependency_injection.dart';
import 'student_lesson_detail_page.dart';

/// 学生班级列表 Provider（用于学习统计）
final _studentClassListForStatisticsProvider =
    FutureProvider.autoDispose<List<ClassInfo>>((ref) async {
  final repository = ref.watch(classRepositoryProvider);
  return repository.getClasses();
});

/// 学员学习统计页面
///
/// 学员查看自己的学习统计入口
///
/// 流程：
/// - 如果只有一个班级，直接跳转到课节详情页
/// - 如果有多个班级，显示班级列表，点击后跳转到课节详情页
class StudentLearningStatisticsPage extends ConsumerWidget {
  const StudentLearningStatisticsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = AppTheme.of(ref);
    final classListAsync = ref.watch(_studentClassListForStatisticsProvider);
    final currentUser = ref.watch(currentUserProvider);

    return Scaffold(
      backgroundColor: theme.background,
      appBar: AppBar(
        title: Text(
          AppLocalizations.of(context).myLearningStatistics,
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
      body: classListAsync.when(
        data: (classes) {
          // 如果只有一个班级，直接跳转
          if (classes.length == 1 && currentUser != null) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              Navigator.of(context).pushReplacement(
                MaterialPageRoute(
                  builder: (_) => StudentLessonDetailPage(
                    classId: classes.first.id,
                    userId: currentUser.id,
                    studentName: currentUser.nickname,
                    isStudentSelf: true,
                  ),
                ),
              );
            });
            return const Center(child: CircularProgressIndicator());
          }

          // 多个班级，显示列表
          return _buildClassList(context, ref, theme, classes, currentUser);
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => _buildError(context, ref, theme, error),
      ),
    );
  }

  Widget _buildClassList(
    BuildContext context,
    WidgetRef ref,
    AppThemeExtension theme,
    List<ClassInfo> classes,
    User? currentUser,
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
            AppLocalizations.of(context).selectClassToView,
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
                  return _buildClassItem(
                    context,
                    theme,
                    classItem,
                    currentUser,
                  );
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
    ClassInfo classItem,
    User? currentUser,
  ) {
    return GestureDetector(
      onTap: () {
        if (currentUser != null) {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => StudentLessonDetailPage(
                classId: classItem.id,
                userId: currentUser.id,
                studentName: currentUser.nickname,
                isStudentSelf: true,
              ),
            ),
          );
        }
      },
      behavior: HitTestBehavior.opaque,
      child: Row(
        children: [
          // 班级信息
          Expanded(
            child: Text(
              classItem.name,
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
            '暂无班级',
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
              ref.invalidate(_studentClassListForStatisticsProvider);
            },
            child: const Text('重试'),
          ),
        ],
      ),
    );
  }
}
