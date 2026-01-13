import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/core.dart';
import '../../../../shared/di/shared_dependency_injection.dart';
import '../../../home/presentation/pages/course_detail_page.dart';

/// 班级列表 Provider
final _classListProvider =
    FutureProvider.autoDispose<List<ClassInfo>>((ref) async {
  final repository = ref.watch(classRepositoryProvider);
  return repository.getClasses();
});

/// 班级课程列表状态
enum _CourseListStatus { initial, loading, loaded, error }

/// 班级课程列表 State
class _CourseListState {
  const _CourseListState({
    required this.status,
    this.courses = const [],
    this.error,
  });

  final _CourseListStatus status;
  final List<Course> courses;
  final String? error;
}

/// 班级课程列表 Provider
final _courseListProvider =
    StateNotifierProvider.autoDispose<_CourseListNotifier, _CourseListState>(
        (ref) {
  return _CourseListNotifier(ref);
});

class _CourseListNotifier extends StateNotifier<_CourseListState> {
  _CourseListNotifier(this._ref)
      : super(const _CourseListState(status: _CourseListStatus.initial));

  final Ref _ref;

  Future<void> loadCourses({required int classId}) async {
    try {
      if (!mounted) return;
      state = const _CourseListState(status: _CourseListStatus.loading);
      final classRepository = _ref.read(classRepositoryProvider);
      final courses = await classRepository.getClassCourses(classId: classId);
      if (!mounted) return;
      state = _CourseListState(
        status: _CourseListStatus.loaded,
        courses: courses,
      );
    } catch (e) {
      if (!mounted) return;
      state = _CourseListState(
        status: _CourseListStatus.error,
        error: e.toString(),
      );
    }
  }
}

/// 班级课程列表页面
///
/// 功能：
/// - 管理员：查看所有班级
/// - 大使：查看自己所属班级
/// - 教师：查看自己所属班级
/// 点击班级 → 显示该班级的所有课程表
class ClassCoursesPage extends ConsumerStatefulWidget {
  const ClassCoursesPage({super.key});

  @override
  ConsumerState<ClassCoursesPage> createState() => _ClassCoursesPageState();
}

class _ClassCoursesPageState extends ConsumerState<ClassCoursesPage> {
  @override
  Widget build(BuildContext context) {
    final theme = AppTheme.of(ref);
    final l10n = AppLocalizations.of(context);
    final classListAsync = ref.watch(_classListProvider);

    return Scaffold(
      backgroundColor: theme.background,
      appBar: AppBar(
        title: Text(
          l10n.classCourseList,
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
          icon: Icon(Icons.arrow_back_ios, size: 20, color: theme.textPrimary),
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
        data: (classes) => _buildClassList(context, classes, theme, l10n),
        loading: () => Center(
          child: CircularProgressIndicator(color: theme.primary),
        ),
        error: (error, stack) => _buildErrorState(context, error, theme, l10n),
      ),
    );
  }

  Widget _buildClassList(
    BuildContext context,
    List<ClassInfo> classes,
    AppThemeExtension theme,
    AppLocalizations l10n,
  ) {
    if (classes.isEmpty) {
      return _buildEmptyState(theme, l10n);
    }

    // 按班级名称排序
    final sortedClasses = List<ClassInfo>.from(classes)
      ..sort((a, b) => a.name.compareTo(b.name));

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: sortedClasses.length,
      separatorBuilder: (context, index) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final classInfo = sortedClasses[index];
        return _buildClassItem(context, classInfo, theme);
      },
    );
  }

  Widget _buildClassItem(
    BuildContext context,
    ClassInfo classInfo,
    AppThemeExtension theme,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: theme.surface,
        borderRadius: BorderRadius.circular(8),
      ),
      child: InkWell(
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => _ClassCourseDetailPage(classInfo: classInfo),
            ),
          );
        },
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(Icons.class_outlined, color: theme.primary, size: 24),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  classInfo.name,
                  style: AppTypography.bodyMedium.copyWith(
                    color: theme.textPrimary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              Icon(Icons.chevron_right, color: theme.textSecondary, size: 20),
            ],
          ),
        ),
      ),
    );
  }

  /// 空状态
  Widget _buildEmptyState(AppThemeExtension theme, AppLocalizations l10n) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.class_outlined,
              size: 64,
              color: theme.textSecondary,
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
      ),
    );
  }

  /// 错误状态
  Widget _buildErrorState(
    BuildContext context,
    Object error,
    AppThemeExtension theme,
    AppLocalizations l10n,
  ) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.error_outline,
              size: 64,
              color: theme.error,
            ),
            const SizedBox(height: 16),
            Text(
              l10n.loadFailed,
              style: TextStyle(
                fontSize: 16,
                color: theme.textSecondary,
              ),
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: () => ref.invalidate(_classListProvider),
              child: Text(l10n.retry),
            ),
          ],
        ),
      ),
    );
  }
}

/// 班级课程详情页面
class _ClassCourseDetailPage extends ConsumerStatefulWidget {
  const _ClassCourseDetailPage({required this.classInfo});

  final ClassInfo classInfo;

  @override
  ConsumerState<_ClassCourseDetailPage> createState() =>
      _ClassCourseDetailPageState();
}

class _ClassCourseDetailPageState
    extends ConsumerState<_ClassCourseDetailPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref
          .read(_courseListProvider.notifier)
          .loadCourses(classId: widget.classInfo.id);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = AppTheme.of(ref);
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(_courseListProvider);

    return Scaffold(
      backgroundColor: theme.background,
      appBar: AppBar(
        title: Text(
          widget.classInfo.name,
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
          icon: Icon(Icons.arrow_back_ios, size: 20, color: theme.textPrimary),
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
      body: _buildContent(context, state, theme, l10n),
    );
  }

  Widget _buildContent(
    BuildContext context,
    _CourseListState state,
    AppThemeExtension theme,
    AppLocalizations l10n,
  ) {
    // 加载中
    if (state.status == _CourseListStatus.loading ||
        state.status == _CourseListStatus.initial) {
      return Center(
        child: CircularProgressIndicator(color: theme.primary),
      );
    }

    // 错误状态
    if (state.status == _CourseListStatus.error) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.error_outline, size: 64, color: theme.error),
              const SizedBox(height: 16),
              Text(
                l10n.loadFailed,
                style: TextStyle(fontSize: 16, color: theme.textSecondary),
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: () => ref
                    .read(_courseListProvider.notifier)
                    .loadCourses(classId: widget.classInfo.id),
                child: Text(l10n.retry),
              ),
            ],
          ),
        ),
      );
    }

    // 空状态
    if (state.courses.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.school_outlined, size: 64, color: theme.textSecondary),
              const SizedBox(height: 16),
              Text(
                l10n.noCourses,
                style: TextStyle(fontSize: 16, color: theme.textSecondary),
              ),
            ],
          ),
        ),
      );
    }

    // 课程列表
    return RefreshIndicator(
      color: theme.primary,
      onRefresh: () async {
        await ref
            .read(_courseListProvider.notifier)
            .loadCourses(classId: widget.classInfo.id);
      },
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        itemCount: state.courses.length,
        separatorBuilder: (context, index) => const SizedBox(height: 0),
        itemBuilder: (context, index) {
          final course = state.courses[index];
          final isFirst = index == 0;
          final isLast = index == state.courses.length - 1;
          return _buildCourseItemWithDecoration(
            context,
            course,
            theme,
            isFirst: isFirst,
            isLast: isLast,
            showDivider: !isLast,
          );
        },
      ),
    );
  }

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
