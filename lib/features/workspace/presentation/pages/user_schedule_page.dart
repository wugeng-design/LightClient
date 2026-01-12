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

/// 人员课程表页面（班级列表）
///
/// 功能：查看指定人员的授课班级列表
/// 流程：教师 → 班级列表（本页面） → 课程列表 → CourseDetailPage
///
/// API:
/// - 班级列表：GET /api/v1/classes/scheduled?userId=xxx (1.1)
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
        data: (classes) {
          if (classes.isEmpty) {
            return Center(
              child: Text(
                '该教师没有授课的班级',
                style: AppTypography.bodyLarge.copyWith(color: theme.textSecondary),
              ),
            );
          }

          // 按班级名称排序
          final sortedClasses = List<ScheduledClass>.from(classes)
            ..sort((a, b) => a.name.compareTo(b.name));

          return RefreshIndicator(
            color: theme.primary,
            onRefresh: () async {
              ref.invalidate(_userScheduleProvider(userId));
            },
            child: ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: sortedClasses.length,
              itemBuilder: (context, index) {
                final scheduledClass = sortedClasses[index];
                final isFirst = index == 0;
                final isLast = index == sortedClasses.length - 1;

                return _buildClassItem(
                  context: context,
                  theme: theme,
                  scheduledClass: scheduledClass,
                  isFirst: isFirst,
                  isLast: isLast,
                );
              },
            ),
          );
        },
        loading: () => Center(
          child: CircularProgressIndicator(color: theme.primary),
        ),
        error: (error, stack) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline, size: 48, color: theme.error),
              const SizedBox(height: 16),
              Text(
                l10n.loadFailed,
                style: AppTypography.bodyLarge.copyWith(color: theme.textSecondary),
              ),
              const SizedBox(height: 16),
              TextButton(
                onPressed: () => ref.invalidate(_userScheduleProvider(userId)),
                child: Text(l10n.retry),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildClassItem({
    required BuildContext context,
    required AppThemeExtension theme,
    required ScheduledClass scheduledClass,
    required bool isFirst,
    required bool isLast,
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
          InkWell(
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => _UserClassCoursesPage(
                    userId: userId,
                    scheduledClass: scheduledClass,
                  ),
                ),
              );
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      scheduledClass.name,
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
          ),
          if (!isLast)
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
}

/// 人员班级课程列表页面（从班级列表点击进入）
///
/// 流程：班级列表 → 课程列表（本页面） → 课程详情
/// API: GET /api/v1/courses/scheduled?classId=xxx&userId=xxx (2.1)
class _UserClassCoursesPage extends ConsumerStatefulWidget {
  const _UserClassCoursesPage({
    required this.userId,
    required this.scheduledClass,
  });

  final int userId;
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
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline, size: 48, color: theme.error),
            const SizedBox(height: 16),
            Text(
              l10n.loadFailed,
              style: AppTypography.bodyLarge.copyWith(color: theme.textSecondary),
            ),
            const SizedBox(height: 16),
            TextButton(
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
      );
    }

    // 空状态
    if (state.courses.isEmpty) {
      return Center(
        child: Text(
          '暂无课程',
          style: AppTypography.bodyLarge.copyWith(color: theme.textSecondary),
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
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: state.courses.length,
        itemBuilder: (context, index) {
          final course = state.courses[index];
          final isFirst = index == 0;
          final isLast = index == state.courses.length - 1;

          return _buildCourseItem(
            context: context,
            theme: theme,
            course: course,
            isFirst: isFirst,
            isLast: isLast,
          );
        },
      ),
    );
  }

  Widget _buildCourseItem({
    required BuildContext context,
    required AppThemeExtension theme,
    required Course course,
    required bool isFirst,
    required bool isLast,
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
          InkWell(
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => CourseDetailPage(courseId: course.id),
                ),
              );
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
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
          ),
          if (!isLast)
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
}
