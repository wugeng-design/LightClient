import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/core.dart';
import '../../../../shared/di/shared_dependency_injection.dart';
import '../../../../shared/widgets/overlay/overlay.dart';

/// 班级列表 Provider
final _classListProvider = FutureProvider.autoDispose<List<ClassInfo>>((ref) async {
  final repository = ref.watch(classRepositoryProvider);
  return repository.getClasses();
});

/// 班级选择器页面
///
/// 功能：
/// - 显示班级列表供选择
/// - 选择后返回选中的班级信息
///
/// 设计规范（Figma 1295:12269）：
/// - 标题：选择班级
/// - 列表项：班级名称 + 右箭头
class ClassSelectorPage extends ConsumerWidget {
  const ClassSelectorPage({
    super.key,
    this.selectedClassId,
  });

  /// 当前选中的班级 ID
  final int? selectedClassId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = AppTheme.of(ref);
    final l10n = AppLocalizations.of(context);
    final classListAsync = ref.watch(_classListProvider);

    return Scaffold(
      backgroundColor: theme.background,
      appBar: AppBar(
        title: Text(l10n.selectClass),
        backgroundColor: theme.surface,
        foregroundColor: theme.textPrimary,
        elevation: 0,
      ),
      body: classListAsync.when(
        data: (classes) {
          if (classes.isEmpty) {
            return Center(
              child: Text(
                '暂无班级',
                style: AppTypography.bodyLarge.copyWith(color: theme.textSecondary),
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.symmetric(vertical: 8),
            itemCount: classes.length,
            separatorBuilder: (context, index) => Divider(
              height: 1,
              indent: 16,
              endIndent: 16,
              color: theme.border,
            ),
            itemBuilder: (context, index) {
              final classInfo = classes[index];
              final isSelected = classInfo.id == selectedClassId;

              return _ClassListItem(
                classInfo: classInfo,
                isSelected: isSelected,
                theme: theme,
                onTap: () => Navigator.of(context).pop(classInfo),
              );
            },
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            AppToast.error(context, '获取班级列表失败');
          });
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '加载失败',
                  style: AppTypography.bodyLarge.copyWith(color: theme.textSecondary),
                ),
                const SizedBox(height: 16),
                TextButton(
                  onPressed: () => ref.invalidate(_classListProvider),
                  child: const Text('重试'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// 班级列表项
class _ClassListItem extends StatelessWidget {
  const _ClassListItem({
    required this.classInfo,
    required this.isSelected,
    required this.theme,
    required this.onTap,
  });

  final ClassInfo classInfo;
  final bool isSelected;
  final AppThemeExtension theme;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        color: theme.surface,
        child: Row(
          children: [
            Expanded(
              child: Text(
                classInfo.name,
                style: AppTypography.bodyLarge.copyWith(
                  color: theme.textPrimary,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                ),
              ),
            ),
            if (isSelected)
              Icon(Icons.check, color: theme.primary, size: 20)
            else
              Icon(Icons.chevron_right, color: theme.textSecondary, size: 20),
          ],
        ),
      ),
    );
  }
}
