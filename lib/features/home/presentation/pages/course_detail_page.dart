import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/core.dart';
import '../../../../core/utils/error_utils.dart';
import '../providers/course_detail_provider.dart';
import '../widgets/course/course_lesson_item.dart';
// import '../widgets/course_selector_panel.dart'; // 暂时隐藏其他课程按钮

/// 课程详情页
///
/// 支持两种入口方式：
/// 1. 从有完整 Course 数据的地方进入 - 使用 [course] 参数
/// 2. 从只有 courseId 的地方进入 - 使用 [courseId] + [initialName]
class CourseDetailPage extends ConsumerStatefulWidget {
  /// 从完整 Course 数据进入
  const CourseDetailPage.fromCourse({
    super.key,
    required Course this.course,
  })  : courseId = null,
        initialName = null;

  /// 从 courseId 进入（兼容旧代码）
  const CourseDetailPage({
    super.key,
    required int this.courseId,
    this.initialName,
  }) : course = null;

  /// 完整的 Course 数据（从列表进入时传入）
  final Course? course;

  /// Course ID（当没有完整数据时使用）
  final int? courseId;

  /// 初始名称
  final String? initialName;

  /// 获取实际的 courseId
  int get _courseId => course?.id ?? courseId!;

  @override
  ConsumerState<CourseDetailPage> createState() => _CourseDetailPageState();
}

class _CourseDetailPageState extends ConsumerState<CourseDetailPage>
    with PageLifecycleLogger {
  late int _currentCourseId;
  Course? _previousCourse; // 保存切换前的课程数据
  bool _isRefreshing = false; // 标记是否正在刷新（切换课程）

  @override
  String get pageName => 'CourseDetailPage';

  @override
  void initState() {
    super.initState();
    _currentCourseId = widget._courseId;
    logPageEnter(params: {'courseId': widget._courseId});
  }

  @override
  void dispose() {
    logPageLeave();
    super.dispose();
  }

  void _onCourseSelected(int courseId) {
    if (courseId == _currentCourseId) return; // 相同课程不处理
    logAction('切换课程', {'from': _currentCourseId, 'to': courseId});

    // 保存当前课程数据，以便切换时继续显示
    final currentState = ref.read(courseDetailProvider(_currentCourseId));

    setState(() {
      _previousCourse = currentState.course;
      _isRefreshing = true;
      _currentCourseId = courseId;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = AppTheme.of(ref);
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(courseDetailProvider(_currentCourseId));

    // 当新数据加载完成时，清除刷新状态和旧数据
    if (_isRefreshing && state.isLoaded) {
      Future.microtask(() {
        if (mounted) {
          setState(() {
            _isRefreshing = false;
            _previousCourse = null;
          });
        }
      });
    }

    // 显示的课程名称：优先显示新数据，否则显示旧数据，最后使用初始名称
    final displayName = state.course?.name ??
        _previousCourse?.name ??
        widget.initialName ??
        l10n.courseDetail;

    return Scaffold(
      backgroundColor: theme.background,
      appBar: AppBar(
        title: Text(displayName),
        backgroundColor: theme.surface,
        foregroundColor: theme.textPrimary,
        elevation: 0,
        // 其他课程按钮（暂时隐藏）
        // TODO: 待产品确认后恢复
        // actions: [
        //   TextButton(
        //     onPressed: () => _showCourseSelector(context),
        //     child: Text(
        //       l10n.otherCourses,
        //       style: AppTypography.labelMedium.copyWith(
        //         color: theme.primary,
        //       ),
        //     ),
        //   ),
        // ],
      ),
      body: _buildContent(context, state, theme, l10n),
    );
  }

  // 暂时隐藏其他课程按钮
  // void _showCourseSelector(BuildContext context) {
  //   showModalBottomSheet(
  //     context: context,
  //     isScrollControlled: true,
  //     backgroundColor: Colors.transparent,
  //     builder: (context) => CourseSelectorPanel(
  //       onCourseSelected: _onCourseSelected,
  //     ),
  //   );
  // }

  Widget _buildContent(
    BuildContext context,
    CourseDetailState state,
    AppThemeExtension theme,
    AppLocalizations l10n,
  ) {
    // 确定要显示的数据：优先显示新数据，切换时显示旧数据
    final displayDetail = state.course ?? _previousCourse;

    // 初次加载（没有任何数据且在加载中）
    if (state.isLoading && displayDetail == null) {
      return Center(
        child: CircularProgressIndicator(color: theme.primary),
      );
    }

    // 错误状态（且没有可显示的数据）
    if (state.isError && displayDetail == null) {
      return _buildError(state, theme, l10n);
    }

    // 完全没有数据
    if (displayDetail == null) {
      return Center(
        child: Text(l10n.noData, style: TextStyle(color: theme.textSecondary)),
      );
    }

    // 切换课程刷新中：显示旧数据 + 顶部加载指示器
    if (_isRefreshing) {
      return Column(
        children: [
          LinearProgressIndicator(
            color: theme.primary,
            backgroundColor: theme.primary.withValues(alpha: 0.2),
          ),
          Expanded(
            child: _buildDetail(context, displayDetail, theme, l10n),
          ),
        ],
      );
    }

    return _buildDetail(context, displayDetail, theme, l10n);
  }

  Widget _buildError(
    CourseDetailState state,
    AppThemeExtension theme,
    AppLocalizations l10n,
  ) {
    // 使用 ErrorUtils 提取用户友好的错误消息
    final errorMessage = ErrorUtils.extractMessage(state.error, fallback: l10n.networkError);

    // 判断是否为网络错误（需要重试按钮）
    final isNetworkError = ErrorUtils.isNetworkError(state.error);

    // 根据错误类型选择图片
    final errorImage = isNetworkError
        ? 'assets/images/empty_network_error.png'
        : 'assets/images/empty_no_permission-426c35.png';

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Image.asset(
            errorImage,
            width: 124,
            height: 124,
          ),
          const SizedBox(height: 20),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Text(
              errorMessage,
              style: AppTypography.bodySmall.copyWith(color: theme.textSecondary),
              textAlign: TextAlign.center,
            ),
          ),
          // 仅网络错误时显示重试按钮
          if (isNetworkError) ...[
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: () => ref
                  .read(courseDetailProvider(_currentCourseId).notifier)
                  .refresh(),
              icon: const Icon(Icons.refresh),
              label: Text(l10n.retry),
              style: ElevatedButton.styleFrom(
                backgroundColor: theme.primary,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDetail(
    BuildContext context,
    Course detail,
    AppThemeExtension theme,
    AppLocalizations l10n,
  ) {
    final chapters = detail.chapters ?? [];
    final bottomPadding = MediaQuery.of(context).viewPadding.bottom;

    // 检查是否有任何课节
    final hasAnyLesson = chapters.any((c) => c.lessons.isNotEmpty);

    return RefreshIndicator(
      color: theme.primary,
      onRefresh: () async {
        await ref
            .read(courseDetailProvider(_currentCourseId).notifier)
            .refresh();
      },
      child: hasAnyLesson
          ? ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.only(top: 8, bottom: 8 + bottomPadding),
              itemCount: chapters.length,
              itemBuilder: (context, index) {
                final chapter = chapters[index];
                return _buildChapterSection(context, chapter, theme, l10n);
              },
            )
          : _buildEmptyLessons(theme, l10n),
    );
  }

  Widget _buildEmptyLessons(AppThemeExtension theme, AppLocalizations l10n) {
    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Image.asset(
                  'assets/images/empty_course.png',
                  width: 124,
                  height: 124,
                ),
                const SizedBox(height: 20),
                Text(
                  l10n.noData,
                  style: AppTypography.bodySmall.copyWith(
                    color: theme.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildChapterSection(
    BuildContext context,
    Chapter chapter,
    AppThemeExtension theme,
    AppLocalizations l10n,
  ) {
    // 如果章节没有课程，不显示
    if (chapter.lessons.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 章节标题
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          child: Text(
            chapter.name,
            style: AppTypography.labelSmall.copyWith(
              color: theme.textSecondary,
              height: 1.2,
            ),
          ),
        ),

        // 课节列表
        ...chapter.lessons.map(
          (lesson) => CourseLessonItem(
            lesson: lesson,
            theme: theme,
            l10n: l10n,
          ),
        ),
      ],
    );
  }
}
