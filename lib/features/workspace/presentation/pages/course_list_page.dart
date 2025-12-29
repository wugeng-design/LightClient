import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/core.dart';
import '../../../../core/utils/error_utils.dart';
import '../../../../shared/di/shared_dependency_injection.dart';
import '../../../home/presentation/pages/course_detail_page.dart';
import '../widgets/class_selector_panel.dart';

/// 班级列表 Provider
final _classListProvider =
    FutureProvider.autoDispose<List<ClassInfo>>((ref) async {
  final repository = ref.watch(classRepositoryProvider);
  return repository.getClasses();
});

/// 课程列表状态
enum CourseListStatus { initial, loading, loaded, error }

/// 课程列表 State
class _CourseListState {
  const _CourseListState({
    required this.status,
    this.courses = const [],
    this.error,
  });

  final CourseListStatus status;
  final List<Course> courses;
  final String? error;
}

/// 课程列表 Provider
///
/// 使用 autoDispose 确保页面关闭时清理，避免用户切换后旧数据残留
final _courseListProvider =
    StateNotifierProvider.autoDispose<_CourseListNotifier, _CourseListState>((ref) {
  return _CourseListNotifier(ref);
});

class _CourseListNotifier extends StateNotifier<_CourseListState> {
  _CourseListNotifier(this._ref)
      : super(const _CourseListState(status: CourseListStatus.initial));

  final Ref _ref;

  Future<void> loadCourses({required int classId}) async {
    debugPrint('📱 [CourseListPage] LOADING courses classId=$classId...');
    try {
      if (!mounted) return;
      state = const _CourseListState(status: CourseListStatus.loading);
      // 使用 ClassRepository.getClassCourses() 调用正确的 API:
      // GET /api/v1/classes/{classId}/courses
      final classRepository = _ref.read(classRepositoryProvider);
      final courses = await classRepository.getClassCourses(classId: classId);
      debugPrint('📱 [CourseListPage] LOADED courses count=${courses.length}');
      if (!mounted) return;
      state = _CourseListState(
        status: CourseListStatus.loaded,
        courses: courses,
      );
    } catch (e) {
      debugPrint('📱 [CourseListPage] ERROR loading courses: $e');
      if (!mounted) return;
      state = _CourseListState(
        status: CourseListStatus.error,
        error: e.toString(),
      );
    }
  }
}

/// 课程列表页面
///
/// 设计规范（Figma 1295:13494）：
/// - 标题：课程详情
/// - 关联班级选择器
/// - 课程列表：课程名称 + 右箭头
class CourseListPage extends ConsumerStatefulWidget {
  const CourseListPage({super.key});

  @override
  ConsumerState<CourseListPage> createState() => _CourseListPageState();
}

class _CourseListPageState extends ConsumerState<CourseListPage>
    with PageLifecycleLogger {
  ClassInfo? _selectedClass;

  @override
  String get pageName => 'CourseListPage';

  @override
  void initState() {
    super.initState();
    logPageEnter();
  }

  @override
  void dispose() {
    logPageLeave();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = AppTheme.of(ref);
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(_courseListProvider);

    return Scaffold(
      backgroundColor: theme.background,
      appBar: AppBar(
        title: Text(l10n.courseDetail),
        backgroundColor: theme.surface,
        foregroundColor: theme.textPrimary,
        elevation: 0,
      ),
      body: Column(
        children: [
          // 关联班级选择器
          _buildClassSelector(context, ref, theme, l10n),
          // 课程列表
          Expanded(
            child: _buildContent(context, ref, state, theme, l10n),
          ),
        ],
      ),
    );
  }

  Widget _buildClassSelector(
    BuildContext context,
    WidgetRef ref,
    AppThemeExtension theme,
    AppLocalizations l10n,
  ) {
    final classListAsync = ref.watch(_classListProvider);

    return classListAsync.when(
      data: (classes) {
        // 默认选中第一个班级并加载该班级的课程
        if (_selectedClass == null && classes.isNotEmpty) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              setState(() => _selectedClass = classes.first);
              // 初始加载时按班级加载课程
              ref.read(_courseListProvider.notifier).loadCourses(classId: classes.first.id);
            }
          });
        }

        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: theme.surface,
            border: Border(
              bottom: BorderSide(color: theme.border, width: 1),
            ),
          ),
          child: InkWell(
            onTap: classes.isEmpty ? null : () => _showClassSelector(context),
            child: Row(
              children: [
                Text(
                  l10n.relatedClass,
                  style: AppTypography.bodyMedium.copyWith(
                    color: theme.textSecondary,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '|',
                  style: AppTypography.bodyMedium.copyWith(
                    color: theme.textSecondary,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _selectedClass?.name ?? (classes.isEmpty ? '暂无班级' : ''),
                    style: AppTypography.bodyMedium.copyWith(
                      color: theme.textPrimary,
                    ),
                  ),
                ),
                if (classes.isNotEmpty)
                  Icon(Icons.keyboard_arrow_down, color: theme.textSecondary, size: 14),
              ],
            ),
          ),
        );
      },
      loading: () => Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: theme.surface,
          border: Border(
            bottom: BorderSide(color: theme.border, width: 1),
          ),
        ),
        child: Row(
          children: [
            Text(
              l10n.relatedClass,
              style: AppTypography.bodyMedium.copyWith(
                color: theme.textSecondary,
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: theme.primary,
              ),
            ),
          ],
        ),
      ),
      error: (error, stack) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: theme.surface,
          border: Border(
            bottom: BorderSide(color: theme.border, width: 1),
          ),
        ),
        child: InkWell(
          onTap: () => ref.invalidate(_classListProvider),
          child: Row(
            children: [
              Text(
                l10n.relatedClass,
                style: AppTypography.bodyMedium.copyWith(
                  color: theme.textSecondary,
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.error_outline, color: theme.error, size: 16),
              const SizedBox(width: 4),
              Text(
                '加载失败，点击重试',
                style: AppTypography.bodySmall.copyWith(
                  color: theme.error,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showClassSelector(BuildContext context) async {
    final result = await ClassSelectorPanel.show(
      context,
      selectedClassId: _selectedClass?.id,
    );
    if (result != null) {
      logAction('切换班级', {'classId': result.id, 'className': result.name});
      setState(() => _selectedClass = result);
      // 切换班级后重新加载课程列表
      ref.read(_courseListProvider.notifier).loadCourses(classId: result.id);
    }
  }

  Widget _buildContent(
    BuildContext context,
    WidgetRef ref,
    _CourseListState state,
    AppThemeExtension theme,
    AppLocalizations l10n,
  ) {
    // 初次加载时显示居中加载指示器
    if (state.status == CourseListStatus.loading && state.courses.isEmpty) {
      return Center(child: CircularProgressIndicator(color: theme.primary));
    }

    // 错误状态且无数据
    if (state.status == CourseListStatus.error && state.courses.isEmpty) {
      // 使用 ErrorUtils 提取用户友好的错误消息
      final errorMessage = ErrorUtils.extractMessage(state.error, fallback: l10n.networkError);
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, size: 48, color: theme.error),
            const SizedBox(height: 16),
            Text(errorMessage, style: TextStyle(color: theme.textSecondary), textAlign: TextAlign.center),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _selectedClass == null
                  ? null
                  : () => ref.read(_courseListProvider.notifier).loadCourses(classId: _selectedClass!.id),
              child: Text(l10n.retry),
            ),
          ],
        ),
      );
    }

    // 有数据或空数据状态，使用下拉刷新
    return RefreshIndicator(
      color: theme.primary,
      onRefresh: () async {
        if (_selectedClass != null) {
          await ref.read(_courseListProvider.notifier).loadCourses(classId: _selectedClass!.id);
        }
      },
      child: state.courses.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                SizedBox(
                  height: MediaQuery.of(context).size.height * 0.5,
                  child: Center(
                    child: Text(l10n.noData, style: TextStyle(color: theme.textSecondary)),
                  ),
                ),
              ],
            )
          : ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              itemCount: state.courses.length,
              separatorBuilder: (context, index) => const SizedBox(height: 0),
              itemBuilder: (context, index) {
                final course = state.courses[index];
                // 第一个和最后一个项目处理圆角
                final isFirst = index == 0;
                final isLast = index == state.courses.length - 1;
                return _buildCourseItemWithDecoration(
                  context, course, theme,
                  isFirst: isFirst,
                  isLast: isLast,
                  showDivider: !isLast,
                );
              },
            ),
    );
  }

  /// 带装饰的课程列表项（处理圆角和分隔线）
  Widget _buildCourseItemWithDecoration(
    BuildContext context,
    Course course,
    AppThemeExtension theme, {
    required bool isFirst,
    required bool isLast,
    required bool showDivider,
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
      child: Column(
        children: [
          _buildCourseItem(context, course, theme),
          if (showDivider)
            Divider(
              height: 1,
              color: theme.border,
              indent: 12,
              endIndent: 12,
            ),
        ],
      ),
    );
  }

  /// 课程列表项 - Figma 1295:13494
  /// 简化样式：课程名称 + 右箭头
  Widget _buildCourseItem(
    BuildContext context,
    Course course,
    AppThemeExtension theme,
  ) {
    return InkWell(
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => CourseDetailPage(courseId: course.id),
          ),
        );
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        child: Row(
          children: [
            Expanded(
              child: Text(
                course.name,
                style: AppTypography.bodyMedium.copyWith(
                  color: theme.textPrimary,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Icon(Icons.chevron_right, color: theme.textSecondary, size: 16),
          ],
        ),
      ),
    );
  }
}

