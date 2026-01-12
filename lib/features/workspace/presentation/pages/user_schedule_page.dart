import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/core.dart';
import '../../../../shared/di/shared_dependency_injection.dart';
import '../../../home/presentation/pages/course_detail_page.dart';
import '../../domain/entities/teaching_schedule.dart';

/// 用户课程表 Provider（带参数）- 调用 API 1.1 获取指定用户的授课班级列表
final _userScheduleProvider = FutureProvider.autoDispose
    .family<List<ScheduledClass>, int>((ref, userId) async {
  final repository = ref.watch(scheduleRepositoryProvider);
  return repository.getScheduledClasses(userId: userId);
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
final _userCourseListProvider =
    StateNotifierProvider.autoDispose<_CourseListNotifier, _CourseListState>(
        (ref) {
  return _CourseListNotifier(ref);
});

class _CourseListNotifier extends StateNotifier<_CourseListState> {
  _CourseListNotifier(this._ref)
      : super(const _CourseListState(status: _CourseListStatus.initial));

  final Ref _ref;

  /// 加载课程列表 - 调用 API 2.1 获取指定用户在指定班级的授课课程列表
  Future<void> loadCourses({required int classId, required int userId}) async {
    try {
      if (!mounted) return;
      state = const _CourseListState(status: _CourseListStatus.loading);
      final scheduleRepository = _ref.read(scheduleRepositoryProvider);
      final courses = await scheduleRepository.getScheduledCourses(
        classId: classId,
        userId: userId,
      );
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

/// 人员课程表页面
///
/// 功能：查看指定人员的授课课程表
/// 流程：教师 → 班级列表 → 课程列表 → CourseDetailPage
/// 1. 无授课班级 → 显示空状态
/// 2. 统一显示班级列表 → 点击进入课程列表
///
/// API:
/// - 班级列表：GET /api/v1/classes/scheduled?userId=xxx (1.1)
/// - 课程列表：GET /api/v1/courses/scheduled?classId=xxx&userId=xxx (2.1)
class UserSchedulePage extends ConsumerWidget {
  const UserSchedulePage({
    super.key,
    required this.userId,
    required this.userName,
  });

  final int userId;
  final String userName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = AppTheme.of(ref);
    final l10n = AppLocalizations.of(context);
    final scheduleAsync = ref.watch(_userScheduleProvider(userId));

    return Scaffold(
      backgroundColor: theme.background,
      appBar: AppBar(
        title: Text(
          userName,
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
      body: scheduleAsync.when(
        data: (classes) => _buildContent(context, ref, classes, theme, l10n),
        loading: () => Center(
          child: CircularProgressIndicator(color: theme.primary),
        ),
        error: (error, stack) => _buildErrorState(context, ref, error, theme, l10n),
      ),
    );
  }

  Widget _buildContent(
    BuildContext context,
    WidgetRef ref,
    List<ScheduledClass> classes,
    AppThemeExtension theme,
    AppLocalizations l10n,
  ) {
    // 无授课班级
    if (classes.isEmpty) {
      return _buildEmptyState(theme, l10n);
    }

    // 统一显示班级列表
    return _buildClassListView(context, classes, theme);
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
              Icons.event_busy_outlined,
              size: 64,
              color: theme.textSecondary,
            ),
            const SizedBox(height: 16),
            Text(
              '该教师没有授课的班级',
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
    WidgetRef ref,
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
              onPressed: () => ref.invalidate(_userScheduleProvider(userId)),
              child: Text(l10n.retry),
            ),
          ],
        ),
      ),
    );
  }

  /// 班级列表视图
  Widget _buildClassListView(
    BuildContext context,
    List<ScheduledClass> classes,
    AppThemeExtension theme,
  ) {
    // 按班级名称排序
    final sortedClasses = List<ScheduledClass>.from(classes)
      ..sort((a, b) => a.name.compareTo(b.name));

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: sortedClasses.length,
      separatorBuilder: (context, index) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final scheduledClass = sortedClasses[index];
        return _buildClassItem(context, scheduledClass, theme);
      },
    );
  }

  Widget _buildClassItem(
    BuildContext context,
    ScheduledClass scheduledClass,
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
              builder: (_) => _UserClassCoursesPage(
                userId: userId,
                userName: userName,
                scheduledClass: scheduledClass,
              ),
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
                  scheduledClass.name,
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
}

/// 人员班级课程列表页面（从班级列表点击进入）
class _UserClassCoursesPage extends ConsumerStatefulWidget {
  const _UserClassCoursesPage({
    required this.userId,
    required this.userName,
    required this.scheduledClass,
  });

  final int userId;
  final String userName;
  final ScheduledClass scheduledClass;

  @override
  ConsumerState<_UserClassCoursesPage> createState() =>
      _UserClassCoursesPageState();
}

class _UserClassCoursesPageState extends ConsumerState<_UserClassCoursesPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(_userCourseListProvider.notifier).loadCourses(
            classId: widget.scheduledClass.id,
            userId: widget.userId,
          );
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = AppTheme.of(ref);
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(_userCourseListProvider);

    return Scaffold(
      backgroundColor: theme.background,
      appBar: AppBar(
        title: Text(
          widget.scheduledClass.name,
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
                    .read(_userCourseListProvider.notifier)
                    .loadCourses(
                      classId: widget.scheduledClass.id,
                      userId: widget.userId,
                    ),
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
                '暂无课程',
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
        await ref.read(_userCourseListProvider.notifier).loadCourses(
              classId: widget.scheduledClass.id,
              userId: widget.userId,
            );
      },
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 人员信息卡片
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: theme.surface,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.person_outline, color: theme.primary, size: 20),
                      const SizedBox(width: 8),
                      Text(
                        widget.userName,
                        style: AppTypography.bodyMedium.copyWith(
                          color: theme.textPrimary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Icon(Icons.class_outlined, color: theme.textSecondary, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          widget.scheduledClass.name,
                          style: AppTypography.bodyMedium.copyWith(
                            color: theme.textSecondary,
                          ),
                        ),
                      ),
                      Text(
                        '${state.courses.length} 门课程',
                        style: AppTypography.bodySmall.copyWith(
                          color: theme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            // 课程列表
            _buildCourseList(context, state.courses, theme),
          ],
        ),
      ),
    );
  }

  Widget _buildCourseList(
    BuildContext context,
    List<Course> courses,
    AppThemeExtension theme,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: theme.surface,
        borderRadius: BorderRadius.circular(8),
      ),
      child: ListView.separated(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: courses.length,
        separatorBuilder: (context, index) => Divider(
          height: 1,
          color: theme.border,
          indent: 12,
          endIndent: 12,
        ),
        itemBuilder: (context, index) {
          final course = courses[index];
          return _buildCourseItem(context, course, theme);
        },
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
