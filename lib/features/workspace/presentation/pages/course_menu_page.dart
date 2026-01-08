import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/core.dart';
import '../../../../shared/di/shared_dependency_injection.dart';
import '../../../home/presentation/pages/course_detail_page.dart';
import 'class_courses_page.dart';
import 'my_schedule_page.dart';
import 'team_schedule_page.dart';

/// 学生班级课程列表 Provider
final _studentClassListProvider =
    FutureProvider.autoDispose<List<ClassInfo>>((ref) async {
  final repository = ref.watch(classRepositoryProvider);
  return repository.getClasses();
});

/// 学生班级课程列表状态
enum _StudentCourseListStatus { initial, loading, loaded, error }

/// 学生班级课程列表 State
class _StudentCourseListState {
  const _StudentCourseListState({
    required this.status,
    this.courses = const [],
    this.error,
  });

  final _StudentCourseListStatus status;
  final List<Course> courses;
  final String? error;
}

/// 学生班级课程列表 Provider
final _studentCourseListProvider = StateNotifierProvider.autoDispose<
    _StudentCourseListNotifier, _StudentCourseListState>((ref) {
  return _StudentCourseListNotifier(ref);
});

class _StudentCourseListNotifier extends StateNotifier<_StudentCourseListState> {
  _StudentCourseListNotifier(this._ref)
      : super(const _StudentCourseListState(status: _StudentCourseListStatus.initial));

  final Ref _ref;

  Future<void> loadCourses({required int classId}) async {
    try {
      if (!mounted) return;
      state = const _StudentCourseListState(status: _StudentCourseListStatus.loading);
      final classRepository = _ref.read(classRepositoryProvider);
      final courses = await classRepository.getClassCourses(classId: classId);
      if (!mounted) return;
      state = _StudentCourseListState(
        status: _StudentCourseListStatus.loaded,
        courses: courses,
      );
    } catch (e) {
      if (!mounted) return;
      state = _StudentCourseListState(
        status: _StudentCourseListStatus.error,
        error: e.toString(),
      );
    }
  }
}

/// 课程列表菜单页面
///
/// 根据用户角色显示不同的内容：
/// - 学生：直接显示所在班级的课程列表
/// - 教师：A（我的课程表）、C（班级课程列表）
/// - 大使（高级教师）：A、B（教师课程表）、C
/// - 管理员（大使长）：A、B、C
class CourseMenuPage extends ConsumerWidget {
  const CourseMenuPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = AppTheme.of(ref);
    final l10n = AppLocalizations.of(context);
    final isStudent = ref.watch(isStudentProvider);
    final isTeacher = ref.watch(isTeacherProvider);
    final isAdmin = ref.watch(isAdminProvider);
    final isSeniorTeacher = ref.watch(isSeniorTeacherProvider);

    // 学生角色直接显示班级课程列表
    if (isStudent && !isTeacher && !isAdmin && !isSeniorTeacher) {
      return _StudentCourseListPage();
    }

    // 大使和管理员可以看到教师课程表
    final showTeacherSchedule = isAdmin || isSeniorTeacher;

    return Scaffold(
      backgroundColor: theme.background,
      appBar: AppBar(
        title: Text(
          l10n.workspaceCourseList,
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
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: theme.surface,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 按钮行
              Wrap(
                spacing: 12,
                runSpacing: 16,
                children: [
                  // A. 我的课程表
                  _buildIconButton(
                    context: context,
                    theme: theme,
                    imageAsset: 'assets/workspace_icons/courses_list.png',
                    label: l10n.mySchedule,
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                            builder: (_) => const MySchedulePage()),
                      );
                    },
                  ),
                  // B. 教师课程表（仅大使和管理员可见）
                  if (showTeacherSchedule)
                    _buildIconButton(
                      context: context,
                      theme: theme,
                      imageAsset: 'assets/workspace_icons/courses_list.png',
                      label: l10n.teacherSchedule,
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                              builder: (_) => const TeamSchedulePage()),
                        );
                      },
                    ),
                  // C. 班级课程列表
                  _buildIconButton(
                    context: context,
                    theme: theme,
                    imageAsset: 'assets/workspace_icons/courses_list.png',
                    label: l10n.classCourseList,
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                            builder: (_) => const ClassCoursesPage()),
                      );
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 图标按钮 - 复用 workspace_page 的样式
  Widget _buildIconButton({
    required BuildContext context,
    required AppThemeExtension theme,
    required String imageAsset,
    required String label,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: 72,
        child: Column(
          children: [
            // 60x60 图标（PNG）
            SizedBox(
              width: 60,
              height: 60,
              child: Image.asset(
                imageAsset,
                width: 60,
                height: 60,
                fit: BoxFit.contain,
              ),
            ),
            const SizedBox(height: 8),
            // 文字标签
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w400,
                color: theme.textPrimary,
              ),
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

/// 学生课程列表页面
///
/// 学生角色直接显示所在班级的课程列表
/// - 单个班级：直接显示课程列表
/// - 多个班级：显示班级选择列表
class _StudentCourseListPage extends ConsumerStatefulWidget {
  @override
  ConsumerState<_StudentCourseListPage> createState() =>
      _StudentCourseListPageState();
}

class _StudentCourseListPageState extends ConsumerState<_StudentCourseListPage> {
  @override
  Widget build(BuildContext context) {
    final theme = AppTheme.of(ref);
    final l10n = AppLocalizations.of(context);
    final classListAsync = ref.watch(_studentClassListProvider);

    return Scaffold(
      backgroundColor: theme.background,
      appBar: AppBar(
        title: Text(
          l10n.workspaceCourseList,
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
        data: (classes) => _buildContent(context, classes, theme, l10n),
        loading: () => Center(
          child: CircularProgressIndicator(color: theme.primary),
        ),
        error: (error, stack) => _buildErrorState(context, error, theme, l10n),
      ),
    );
  }

  Widget _buildContent(
    BuildContext context,
    List<ClassInfo> classes,
    AppThemeExtension theme,
    AppLocalizations l10n,
  ) {
    // 无班级
    if (classes.isEmpty) {
      return _buildEmptyState(theme, l10n);
    }

    // 单个班级：直接显示课程列表
    if (classes.length == 1) {
      final singleClass = classes.first;
      return _StudentClassCoursesView(classInfo: singleClass);
    }

    // 多个班级：显示班级选择列表
    return _buildClassList(context, classes, theme, l10n);
  }

  Widget _buildClassList(
    BuildContext context,
    List<ClassInfo> classes,
    AppThemeExtension theme,
    AppLocalizations l10n,
  ) {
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
              builder: (_) => _StudentClassCoursesDetailPage(classInfo: classInfo),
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
              onPressed: () => ref.invalidate(_studentClassListProvider),
              child: Text(l10n.retry),
            ),
          ],
        ),
      ),
    );
  }
}

/// 学生单班级课程列表视图（内嵌在页面中）
class _StudentClassCoursesView extends ConsumerStatefulWidget {
  const _StudentClassCoursesView({required this.classInfo});

  final ClassInfo classInfo;

  @override
  ConsumerState<_StudentClassCoursesView> createState() =>
      _StudentClassCoursesViewState();
}

class _StudentClassCoursesViewState
    extends ConsumerState<_StudentClassCoursesView> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref
          .read(_studentCourseListProvider.notifier)
          .loadCourses(classId: widget.classInfo.id);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = AppTheme.of(ref);
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(_studentCourseListProvider);

    return _buildContent(context, state, theme, l10n);
  }

  Widget _buildContent(
    BuildContext context,
    _StudentCourseListState state,
    AppThemeExtension theme,
    AppLocalizations l10n,
  ) {
    // 加载中
    if (state.status == _StudentCourseListStatus.loading ||
        state.status == _StudentCourseListStatus.initial) {
      return Center(
        child: CircularProgressIndicator(color: theme.primary),
      );
    }

    // 错误状态
    if (state.status == _StudentCourseListStatus.error) {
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
                    .read(_studentCourseListProvider.notifier)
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
            .read(_studentCourseListProvider.notifier)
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

/// 学生班级课程详情页面（从班级列表点击进入）
class _StudentClassCoursesDetailPage extends ConsumerStatefulWidget {
  const _StudentClassCoursesDetailPage({required this.classInfo});

  final ClassInfo classInfo;

  @override
  ConsumerState<_StudentClassCoursesDetailPage> createState() =>
      _StudentClassCoursesDetailPageState();
}

class _StudentClassCoursesDetailPageState
    extends ConsumerState<_StudentClassCoursesDetailPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref
          .read(_studentCourseListProvider.notifier)
          .loadCourses(classId: widget.classInfo.id);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = AppTheme.of(ref);
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(_studentCourseListProvider);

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
    _StudentCourseListState state,
    AppThemeExtension theme,
    AppLocalizations l10n,
  ) {
    // 加载中
    if (state.status == _StudentCourseListStatus.loading ||
        state.status == _StudentCourseListStatus.initial) {
      return Center(
        child: CircularProgressIndicator(color: theme.primary),
      );
    }

    // 错误状态
    if (state.status == _StudentCourseListStatus.error) {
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
                    .read(_studentCourseListProvider.notifier)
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
            .read(_studentCourseListProvider.notifier)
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
