import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/core.dart';
import '../../../../core/utils/error_utils.dart';
import '../../../../shared/di/shared_dependency_injection.dart';
import '../../../../shared/widgets/overlay/app_toast.dart';
import '../../../home/presentation/pages/lesson_detail_page.dart';

/// 作业列表状态
enum HomeworkListStatus { initial, loading, loaded, error }

/// 作业列表 State
class _HomeworkListState {
  const _HomeworkListState({
    required this.status,
    this.assignments = const [],
    this.error,
  });

  final HomeworkListStatus status;
  final List<Lesson> assignments;
  final String? error;
}

/// 作业列表 Provider
///
/// 使用 autoDispose 确保页面关闭时清理，避免用户切换后旧数据残留
final _homeworkListProvider =
    StateNotifierProvider.autoDispose<_HomeworkListNotifier, _HomeworkListState>((ref) {
  return _HomeworkListNotifier(ref);
});

class _HomeworkListNotifier extends StateNotifier<_HomeworkListState> {
  _HomeworkListNotifier(this._ref)
      : super(const _HomeworkListState(status: HomeworkListStatus.initial)) {
    loadAssignments();
  }

  final Ref _ref;

  Future<void> loadAssignments() async {
    try {
      if (!mounted) return;
      state = const _HomeworkListState(status: HomeworkListStatus.loading);
      final lessonRepository = _ref.read(lessonRepositoryProvider);
      final assignments = await lessonRepository.getMyAssignments();
      if (!mounted) return;
      state = _HomeworkListState(
        status: HomeworkListStatus.loaded,
        assignments: assignments,
      );
    } catch (e) {
      if (!mounted) return;
      state = _HomeworkListState(
        status: HomeworkListStatus.error,
        error: e.toString(),
      );
    }
  }

  /// 下拉刷新（保留旧数据，失败时返回错误信息）
  Future<String?> refresh() async {
    try {
      final lessonRepository = _ref.read(lessonRepositoryProvider);
      final assignments = await lessonRepository.getMyAssignments();
      if (!mounted) return null;
      state = _HomeworkListState(
        status: HomeworkListStatus.loaded,
        assignments: assignments,
      );
      return null;
    } catch (e) {
      // 如果有旧数据，保留旧数据并返回错误
      if (state.assignments.isNotEmpty) {
        return e.toString();
      }
      // 没有旧数据，设置 error 状态
      if (!mounted) return null;
      state = _HomeworkListState(
        status: HomeworkListStatus.error,
        error: e.toString(),
      );
      return null;
    }
  }
}

/// 作业列表页面
class HomeworkListPage extends ConsumerWidget {
  const HomeworkListPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = AppTheme.of(ref);
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(_homeworkListProvider);

    return Scaffold(
      backgroundColor: theme.background,
      appBar: AppBar(
        title: Text(l10n.workspaceHomeworkList),
        backgroundColor: theme.surface,
        foregroundColor: theme.textPrimary,
        elevation: 0,
      ),
      body: _buildContent(context, ref, state, theme, l10n),
    );
  }

  Widget _buildContent(
    BuildContext context,
    WidgetRef ref,
    _HomeworkListState state,
    AppThemeExtension theme,
    AppLocalizations l10n,
  ) {
    if (state.status == HomeworkListStatus.loading) {
      return Center(child: CircularProgressIndicator(color: theme.primary));
    }

    if (state.status == HomeworkListStatus.error) {
      // 使用 ErrorUtils 提取用户友好的错误消息
      final errorMessage = ErrorUtils.extractMessage(state.error, fallback: l10n.networkError);
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, size: 48, color: theme.error),
            const SizedBox(height: 16),
            Text(errorMessage,
                style: TextStyle(color: theme.textSecondary),
                textAlign: TextAlign.center),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () =>
                  ref.read(_homeworkListProvider.notifier).loadAssignments(),
              child: Text(l10n.retry),
            ),
          ],
        ),
      );
    }

    if (state.assignments.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.assignment_outlined,
                size: 64, color: theme.textSecondary),
            const SizedBox(height: 16),
            Text(l10n.homeworkEmpty,
                style: TextStyle(color: theme.textSecondary)),
          ],
        ),
      );
    }

    final bottomPadding = MediaQuery.of(context).viewPadding.bottom;
    return RefreshIndicator(
      onRefresh: () async {
        final error = await ref.read(_homeworkListProvider.notifier).refresh();
        if (error != null && context.mounted) {
          final message = ErrorUtils.extractMessage(error, fallback: l10n.networkError);
          AppToast.error(context, message);
        }
      },
      color: theme.primary,
      child: ListView.separated(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + bottomPadding),
        itemCount: state.assignments.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (context, index) {
          final assignment = state.assignments[index];
          return _buildAssignmentItem(context, assignment, theme);
        },
      ),
    );
  }

  Widget _buildAssignmentItem(
    BuildContext context,
    Lesson assignment,
    AppThemeExtension theme,
  ) {
    final dateFormat = DateFormat('yyyy-MM-dd HH:mm');
    final deadline =
        DateTime.fromMillisecondsSinceEpoch(assignment.endTime * 1000);
    final isExpired = deadline.isBefore(DateTime.now());

    return InkWell(
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => LessonDetailPage.fromLesson(
              lesson: assignment,
              showAllCoursesButton: false, // 作业列表入口不显示"全部课程"按钮
            ),
          ),
        );
      },
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: theme.surface,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: (isExpired ? theme.error : theme.primary)
                        .withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    Icons.assignment,
                    color: isExpired ? theme.error : theme.primary,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        assignment.name,
                        style: AppTypography.labelLarge.copyWith(
                          color: theme.textPrimary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        assignment.displayCourseName,
                        style: AppTypography.bodySmall.copyWith(
                          color: theme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right, color: theme.textSecondary, size: 20),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(Icons.access_time,
                    size: 14, color: isExpired ? theme.error : theme.textSecondary),
                const SizedBox(width: 4),
                Text(
                  '截止: ${dateFormat.format(deadline)}',
                  style: AppTypography.bodySmall.copyWith(
                    color: isExpired ? theme.error : theme.textSecondary,
                  ),
                ),
                if (isExpired) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: theme.error.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      '已截止',
                      style: AppTypography.bodySmall.copyWith(
                        color: theme.error,
                        fontSize: 10,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
