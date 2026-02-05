import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/core.dart';
import '../../../../shared/di/shared_dependency_injection.dart';
import 'class_students_statistics_page.dart';
import 'student_learning_statistics_page.dart';

/// 班长班级列表 Provider（用于学习统计）
final _classMonitorClassListProvider =
    FutureProvider.autoDispose<List<ClassInfo>>((ref) async {
  final repository = ref.watch(classRepositoryProvider);
  return repository.getClasses();
});

/// 班长学习统计选择页面
///
/// 基于 Figma 设计 (4864:14667)
///
/// 班长角色可以选择：
/// - 我的学习统计：查看自己的学习进度和未完成课节
/// - 班级学习统计：查看班级学员的学习完成情况
class ClassMonitorLearningStatisticsPage extends ConsumerWidget {
  const ClassMonitorLearningStatisticsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = AppTheme.of(ref);
    final l10n = AppLocalizations.of(context);
    final currentUser = ref.watch(currentUserProvider);
    final classListAsync = ref.watch(_classMonitorClassListProvider);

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
      body: classListAsync.when(
        data: (classes) => _buildContent(
          context,
          ref,
          theme,
          l10n,
          classes,
          currentUser,
        ),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => _buildError(context, ref, theme, l10n, error),
      ),
    );
  }

  Widget _buildContent(
    BuildContext context,
    WidgetRef ref,
    AppThemeExtension theme,
    AppLocalizations l10n,
    List<ClassInfo> classes,
    User? currentUser,
  ) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          // 我的学习统计卡片
          _buildOptionCard(
            context: context,
            theme: theme,
            iconAsset: 'assets/workspace_icons/my_learning_statistics.png',
            title: l10n.myLearningStatistics,
            subtitle: l10n.myLearningStatisticsDesc,
            isHighlighted: false,
            onTap: () => _navigateToMyStatistics(context),
          ),
          const SizedBox(height: 16),
          // 班级学习统计卡片
          _buildOptionCard(
            context: context,
            theme: theme,
            iconAsset: 'assets/workspace_icons/class_learning_statistics.png',
            title: l10n.classLearningStatistics,
            subtitle: l10n.classLearningStatisticsDesc,
            isHighlighted: true,
            onTap: () => _navigateToClassStatistics(
              context,
              classes,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOptionCard({
    required BuildContext context,
    required AppThemeExtension theme,
    required String iconAsset,
    required String title,
    required String subtitle,
    required bool isHighlighted,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: theme.surface,
          borderRadius: BorderRadius.circular(16),
          border: isHighlighted
              ? Border.all(color: const Color(0xFF166FFF), width: 2)
              : null,
        ),
        child: Row(
          children: [
            // 图标
            Image.asset(
              iconAsset,
              width: 70,
              height: 70,
              fit: BoxFit.contain,
            ),
            const SizedBox(width: 16),
            // 文字内容
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: theme.textPrimary,
                      height: 1.375,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w400,
                      color: theme.textSecondary,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _navigateToMyStatistics(BuildContext context) {
    // 直接跳转到学员学习统计页面，该页面会处理班级选择逻辑
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const StudentLearningStatisticsPage(),
      ),
    );
  }

  void _navigateToClassStatistics(
    BuildContext context,
    List<ClassInfo> classes,
  ) {
    if (classes.isEmpty) return;

    if (classes.length == 1) {
      // 只有一个班级，直接跳转
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ClassStudentsStatisticsPage(
            classId: classes.first.id,
            className: classes.first.name,
          ),
        ),
      );
    } else {
      // 多个班级，显示班级选择
      _showClassSelectionSheet(
        context,
        classes,
        (classInfo) {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => ClassStudentsStatisticsPage(
                classId: classInfo.id,
                className: classInfo.name,
              ),
            ),
          );
        },
      );
    }
  }

  void _showClassSelectionSheet(
    BuildContext context,
    List<ClassInfo> classes,
    void Function(ClassInfo) onSelect,
  ) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => _ClassSelectionSheet(
        classes: classes,
        onSelect: (classInfo) {
          Navigator.of(context).pop();
          onSelect(classInfo);
        },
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
              ref.invalidate(_classMonitorClassListProvider);
            },
            child: Text(l10n.retry),
          ),
        ],
      ),
    );
  }
}

/// 班级选择底部弹窗
class _ClassSelectionSheet extends StatelessWidget {
  const _ClassSelectionSheet({
    required this.classes,
    required this.onSelect,
  });

  final List<ClassInfo> classes;
  final void Function(ClassInfo) onSelect;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // 标题栏
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    l10n.pleaseSelectClass,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  GestureDetector(
                    onTap: () => Navigator.of(context).pop(),
                    child: const Icon(Icons.close, size: 24),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            // 班级列表
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.4,
              ),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: classes.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final classInfo = classes[index];
                  return ListTile(
                    title: Text(classInfo.name),
                    trailing: const Icon(Icons.chevron_right, size: 18),
                    onTap: () => onSelect(classInfo),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
