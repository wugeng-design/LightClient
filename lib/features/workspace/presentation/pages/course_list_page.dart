import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/core.dart';
import '../../../../shared/di/shared_dependency_injection.dart';
import '../../../../shared/widgets/overlay/bottom_sheet_title.dart';
import '../../../home/presentation/pages/course_detail_page.dart';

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
final _courseListProvider =
    StateNotifierProvider<_CourseListNotifier, _CourseListState>((ref) {
  return _CourseListNotifier(ref);
});

class _CourseListNotifier extends StateNotifier<_CourseListState> {
  _CourseListNotifier(this._ref)
      : super(const _CourseListState(status: CourseListStatus.initial));

  final Ref _ref;

  Future<void> loadCourses({required int classId}) async {
    debugPrint('📱 [CourseListPage] LOADING courses classId=$classId...');
    try {
      state = const _CourseListState(status: CourseListStatus.loading);
      // 使用 ClassRepository.getClassCourses() 调用正确的 API:
      // GET /api/v1/classes/{classId}/courses
      final classRepository = _ref.read(classRepositoryProvider);
      final courses = await classRepository.getClassCourses(classId: classId);
      debugPrint('📱 [CourseListPage] LOADED courses count=${courses.length}');
      state = _CourseListState(
        status: CourseListStatus.loaded,
        courses: courses,
      );
    } catch (e) {
      debugPrint('📱 [CourseListPage] ERROR loading courses: $e');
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
            onTap: classes.isEmpty ? null : () => _showClassSelector(context, classes),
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

  void _showClassSelector(BuildContext context, List<ClassInfo> classes) {
    showModalBottomSheet(
      context: context,
      useSafeArea: true,
      builder: (context) => _ClassSelectorSheet(
        classes: classes,
        selectedId: _selectedClass?.id,
        onSelected: (classInfo) {
          logAction('切换班级', {'classId': classInfo.id, 'className': classInfo.name});
          setState(() => _selectedClass = classInfo);
          // 切换班级后重新加载课程列表
          ref.read(_courseListProvider.notifier).loadCourses(classId: classInfo.id);
          Navigator.pop(context);
        },
      ),
    );
  }

  Widget _buildContent(
    BuildContext context,
    WidgetRef ref,
    _CourseListState state,
    AppThemeExtension theme,
    AppLocalizations l10n,
  ) {
    if (state.status == CourseListStatus.loading) {
      return Center(child: CircularProgressIndicator(color: theme.primary));
    }

    if (state.status == CourseListStatus.error) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, size: 48, color: theme.error),
            const SizedBox(height: 16),
            Text(l10n.networkError, style: TextStyle(color: theme.textSecondary)),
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

    if (state.courses.isEmpty) {
      return Center(
        child: Text(l10n.noData, style: TextStyle(color: theme.textSecondary)),
      );
    }

    return Container(
      margin: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.surface,
        borderRadius: BorderRadius.circular(8),
      ),
      clipBehavior: Clip.antiAlias,
      child: ListView.separated(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: state.courses.length,
        separatorBuilder: (context, index) => Divider(
          height: 1,
          color: theme.border,
          indent: 12,
          endIndent: 12,
        ),
        itemBuilder: (context, index) {
          final course = state.courses[index];
          return _buildCourseItem(context, course, theme);
        },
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

/// 班级选择器底部弹窗
class _ClassSelectorSheet extends StatelessWidget {
  const _ClassSelectorSheet({
    required this.classes,
    required this.selectedId,
    required this.onSelected,
  });

  final List<ClassInfo> classes;
  final int? selectedId;
  final ValueChanged<ClassInfo> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          BottomSheetTitle(
            title: '选择班级',
            onClose: () => Navigator.pop(context),
          ),
          ...classes.map((classInfo) => ListTile(
            title: Text(classInfo.name),
            trailing: classInfo.id == selectedId
                ? Icon(Icons.check, color: theme.colorScheme.primary)
                : null,
            onTap: () => onSelected(classInfo),
          )),
        ],
      ),
    );
  }
}
