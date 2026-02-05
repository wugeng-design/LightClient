import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/config/dist_config.dart';
import '../../../../core/core.dart';
import '../../../../core/utils/error_utils.dart';
import '../../../../shared/di/shared_dependency_injection.dart';
import '../../../../shared/utils/lesson_action_utils.dart';
import '../../../im_v2/presentation/services/im_navigation_service.dart';
import '../providers/lesson_detail_provider.dart';
import '../../../../shared/widgets/video_player/video_player.dart';
import '../widgets/lesson/lesson_attachments_list.dart';
import '../widgets/lesson/lesson_detail_card.dart';
import '../widgets/lesson/lesson_discussion_button.dart';
import '../widgets/lesson/lesson_live_button.dart';
// import 'course_detail_page.dart'; // 暂时隐藏全部课程按钮

/// 小节详情页
///
/// 支持两种入口方式：
/// 1. 从有完整 Lesson 数据的地方进入（如首页、课程详情、作业列表）- 使用 [lesson] 参数
/// 2. 从只有 lessonId 的地方进入 - 使用 [lessonId] + [initialName]
class LessonDetailPage extends ConsumerStatefulWidget {
  /// 从完整 Lesson 数据进入
  const LessonDetailPage.fromLesson({
    super.key,
    required Lesson this.lesson,
    this.showAllCoursesButton = true,
  }) : lessonId = null,
       initialName = null;

  /// 从 lessonId 进入（兼容旧代码）
  const LessonDetailPage({
    super.key,
    required int this.lessonId,
    this.initialName,
    this.showAllCoursesButton = true,
  }) : lesson = null;

  /// 完整的 Lesson 数据（从列表进入时传入）
  final Lesson? lesson;

  /// Lesson ID（当没有完整数据时使用）
  final int? lessonId;

  /// 初始名称（用于只有 lessonId 的场景，在详情加载前显示）
  final String? initialName;

  /// 是否显示"全部课程"按钮
  final bool showAllCoursesButton;

  /// 获取实际的 lessonId
  int get _lessonId => lesson?.id ?? lessonId!;

  @override
  ConsumerState<LessonDetailPage> createState() => _LessonDetailPageState();
}

class _LessonDetailPageState extends ConsumerState<LessonDetailPage> {
  // 滚动控制器（用于图文课进度追踪）
  ScrollController? _scrollController;

  // 图文课进度上报相关
  Timer? _scrollReportTimer;
  int _lastReportedScrollProgress = 0;
  int _maxScrollProgress = 0;
  bool _hasReportedComplete = false; // 避免重复上报100%

  /// 自动上报间隔（秒）
  static const int _scrollReportIntervalSeconds = 5;

  /// 底部容差（像素），距底部小于此值视为滚动到底
  static const double _bottomThreshold = 5.0;

  @override
  void initState() {
    super.initState();
    _initScrollTracking();
  }

  @override
  void dispose() {
    _stopScrollTracking();
    _scrollController?.dispose();
    super.dispose();
  }

  /// 初始化滚动追踪（仅图文课）
  void _initScrollTracking() {
    // 延迟初始化，等待 widget 构建完成后判断课程类型
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _setupScrollControllerIfNeeded();
    });
  }

  /// 根据课程类型设置滚动控制器
  void _setupScrollControllerIfNeeded() {
    final state = ref.read(lessonDetailProvider(widget._lessonId));
    final lessonType = state.lesson?.lessonType ?? widget.lesson?.lessonType;

    if (lessonType == LessonType.text && _scrollController == null) {
      _scrollController = ScrollController();
      _scrollController!.addListener(_onScroll);
      // 启动定时上报
      _scrollReportTimer = Timer.periodic(
        Duration(seconds: _scrollReportIntervalSeconds),
        (_) => _doScrollReport(),
      );
      // 延迟检查内容是否需要滚动，若不需要则直接上报100%
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _checkAndReportIfNoScroll();
      });
      setState(() {});
    }
  }

  /// 检查内容是否无需滚动，若无需滚动则直接上报100%
  void _checkAndReportIfNoScroll() {
    if (_scrollController == null || !_scrollController!.hasClients) return;
    if (_hasReportedComplete) return;

    final maxExtent = _scrollController!.position.maxScrollExtent;
    if (maxExtent <= 0) {
      // 内容无需滚动，直接设置为100%
      _maxScrollProgress = 100;
      _hasReportedComplete = true;
      _doScrollReport();
    }
  }

  /// 停止滚动追踪
  void _stopScrollTracking() {
    _scrollReportTimer?.cancel();
    _scrollReportTimer = null;
    // 退出前上报最后的进度
    _flushScrollProgress();
  }

  /// 处理滚动事件
  void _onScroll() {
    if (_scrollController == null || !_scrollController!.hasClients) return;

    final maxExtent = _scrollController!.position.maxScrollExtent;
    if (maxExtent <= 0) return;

    final currentPosition = _scrollController!.position.pixels;

    // 距底部小于阈值时视为100%
    final isAtBottom = (maxExtent - currentPosition) <= _bottomThreshold;
    final progress = isAtBottom
        ? 100
        : ((currentPosition / maxExtent) * 100).round().clamp(0, 99);

    // 只记录最大进度（用户可能会回滚）
    if (progress > _maxScrollProgress) {
      _maxScrollProgress = progress;

      // 滚动到100%时立即上报，不等定时器
      if (progress == 100 && !_hasReportedComplete) {
        _hasReportedComplete = true;
        _doScrollReport();
      }
    }
  }

  /// 执行滚动进度上报
  Future<void> _doScrollReport() async {
    // 只有进度有变化时才上报
    if (_maxScrollProgress <= _lastReportedScrollProgress) return;

    try {
      final progressService = ref.read(progressReportServiceProvider);
      await progressService.reportTextProgress(
        lessonId: widget._lessonId,
        scrollProgress: _maxScrollProgress,
      );
      _lastReportedScrollProgress = _maxScrollProgress;
    } catch (e) {
      debugPrint('📜 图文课进度上报失败: $e');
    }
  }

  /// 退出前立即上报
  void _flushScrollProgress() {
    if (_maxScrollProgress > _lastReportedScrollProgress) {
      final progressService = ref.read(progressReportServiceProvider);
      progressService.flushPendingReport(lessonId: widget._lessonId);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = AppTheme.of(ref);
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(lessonDetailProvider(widget._lessonId));

    // 监听课程类型变化，动态设置滚动追踪
    final lessonType = state.lesson?.lessonType ?? widget.lesson?.lessonType;
    if (lessonType == LessonType.text && _scrollController == null) {
      _setupScrollControllerIfNeeded();
    }

    return Scaffold(
      backgroundColor: theme.background,
      appBar: _buildAppBar(context, state, theme, l10n),
      body: _buildContent(context, ref, state, theme, l10n),
    );
  }

  /// 获取显示用的名称：优先 API 数据 > 传入的 Lesson > initialName > fallback
  String _getDisplayName(LessonDetailState state, AppLocalizations l10n) {
    return state.lesson?.name ??
        widget.lesson?.name ??
        widget.initialName ??
        l10n.lessonDetail;
  }

  PreferredSizeWidget _buildAppBar(
    BuildContext context,
    LessonDetailState state,
    AppThemeExtension theme,
    AppLocalizations l10n,
  ) {
    // 优先用 API 数据，否则用传入的 Lesson 数据
    // final courseId = state.lesson?.courseId ?? widget.lesson?.courseId; // 暂时隐藏全部课程按钮
    final lessonType = state.lesson?.lessonType ?? widget.lesson?.lessonType;
    final isVideoLesson = lessonType == LessonType.video;

    return AppBar(
      title: Text(_getDisplayName(state, l10n)),
      backgroundColor: theme.surface,
      foregroundColor: theme.textPrimary,
      elevation: 0,
      actions: [
        // 录播课 Debug 入口（仅内部测试模式显示）
        if (DistConfig.isInternalDist && isVideoLesson)
          IconButton(
            icon: const Icon(Icons.bug_report),
            tooltip: '视频播放器调试',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const VideoPlayerDebugPage(),
                ),
              );
            },
          ),
        // 全部课程按钮（暂时隐藏）
        // TODO: 待产品确认后恢复
        // if (showAllCoursesButton && courseId != null)
        //   TextButton(
        //     onPressed: () {
        //       Navigator.of(context).push(
        //         MaterialPageRoute(
        //           builder: (_) => CourseDetailPage(courseId: courseId),
        //         ),
        //       );
        //     },
        //     child: Text(
        //       l10n.allCourses,
        //       style: AppTypography.labelMedium.copyWith(
        //         color: theme.primary,
        //       ),
        //     ),
        //   ),
      ],
    );
  }

  Widget _buildContent(
    BuildContext context,
    WidgetRef ref,
    LessonDetailState state,
    AppThemeExtension theme,
    AppLocalizations l10n,
  ) {
    // 优先使用 API 返回的详情，否则用传入的 Lesson 加速显示
    final detail = state.lesson;
    final displayDetail = detail ?? widget.lesson;

    // 初次加载时（API 数据还未返回），显示加载中
    // 避免先显示列表页传入的数据，再切换到错误页面导致闪烁
    if (state.isLoading && detail == null) {
      return Center(child: CircularProgressIndicator(color: theme.primary));
    }

    if (state.isError) {
      return _buildError(ref, state, theme, l10n);
    }

    if (displayDetail == null) {
      // 没有任何数据，显示加载中
      return Center(child: CircularProgressIndicator(color: theme.primary));
    }

    // 获取按钮配置（基于课程类型和用户角色）
    final user = ref.watch(currentUserProvider);
    final buttonConfig = LessonActionUtils.getDetailPageConfig(
      lessonType: displayDetail.lessonType,
      user: user,
      l10n: l10n,
    );
    final showBottomButton =
        buttonConfig.showButton && buttonConfig.buttonText != null;

    return Column(
      children: [
        Expanded(
          child: Stack(
            children: [
              _buildDetail(
                context,
                ref,
                displayDetail,
                theme,
                l10n,
                hasBottomButton: showBottomButton,
              ),
              // 如果正在加载且使用的是加速数据，显示顶部加载指示
              if (state.isLoading && detail == null)
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: LinearProgressIndicator(
                    backgroundColor: Colors.transparent,
                    color: theme.primary,
                  ),
                ),
            ],
          ),
        ),
        // 底部固定按钮（直播课、讨论课、作业课学员）
        if (showBottomButton)
          _buildBottomButton(
            context,
            ref,
            displayDetail,
            buttonConfig,
            theme,
            l10n,
          ),
      ],
    );
  }

  /// 底部固定按钮区域
  ///
  /// 根据课程类型显示不同按钮：
  /// - 直播课：进入直播（使用 LessonLiveButton 处理时间逻辑）
  /// - 讨论课：参与讨论（使用 LessonDiscussionButton 处理时间逻辑）
  /// - 作业课（学员）：交作业
  Widget _buildBottomButton(
    BuildContext context,
    WidgetRef ref,
    Lesson detail,
    LessonActionConfig config,
    AppThemeExtension theme,
    AppLocalizations l10n,
  ) {
    return Container(
      padding: const EdgeInsets.fromLTRB(30, 16, 30, 34),
      decoration: BoxDecoration(color: theme.background),
      child: SafeArea(
        top: false,
        child: _buildButtonByType(context, ref, detail, config, theme, l10n),
      ),
    );
  }

  /// 根据课程类型构建按钮
  Widget _buildButtonByType(
    BuildContext context,
    WidgetRef ref,
    Lesson detail,
    LessonActionConfig config,
    AppThemeExtension theme,
    AppLocalizations l10n,
  ) {
    switch (detail.lessonType) {
      case LessonType.live:
        // 直播课使用专用组件处理时间逻辑
        return LessonLiveButton(detail: detail, theme: theme, l10n: l10n);
      case LessonType.discussion:
        // 讨论课使用专用组件处理时间逻辑
        return LessonDiscussionButton(detail: detail, theme: theme, l10n: l10n);
      default:
        // 其他类型使用通用按钮
        return _buildGenericActionButton(
          context,
          ref,
          detail,
          config,
          theme,
          l10n,
        );
    }
  }

  /// 通用操作按钮（作业课）
  Widget _buildGenericActionButton(
    BuildContext context,
    WidgetRef ref,
    Lesson detail,
    LessonActionConfig config,
    AppThemeExtension theme,
    AppLocalizations l10n,
  ) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // 提示文字（仅作业课显示）
        if (detail.lessonType == LessonType.assignment)
          Text(
            l10n.lessonHintAssignmentSubmit,
            style: AppTypography.bodySmall.copyWith(
              color: theme.textSecondary,
              fontSize: 12,
            ),
          ),
        if (detail.lessonType == LessonType.assignment)
          const SizedBox(height: 12),
        // 按钮
        SizedBox(
          width: double.infinity,
          height: 50,
          child: ElevatedButton(
            onPressed: () => _handleActionButtonTap(context, ref, detail),
            style: ElevatedButton.styleFrom(
              backgroundColor: theme.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(30),
              ),
              elevation: 0,
            ),
            child: Text(
              config.buttonText!,
              style: AppTypography.labelLarge.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w600,
                fontSize: 17,
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// 处理按钮点击（讨论课、作业课）
  Future<void> _handleActionButtonTap(
    BuildContext context,
    WidgetRef ref,
    Lesson detail,
  ) async {
    switch (detail.lessonType) {
      case LessonType.discussion:
        // 讨论课：跳转到班级群聊
        await ImNavigationService.openGroupChat(
          context: context,
          ref: ref,
          groupBareJid: detail.classBareJid,
          groupName: detail.className,
        );
      case LessonType.assignment:
        // 作业课：跳转到班级群聊交作业
        await _submitAssignment(context, ref, detail);
      default:
        break;
    }
  }

  Widget _buildError(
    WidgetRef ref,
    LessonDetailState state,
    AppThemeExtension theme,
    AppLocalizations l10n,
  ) {
    // 使用 ErrorUtils 提取用户友好的错误消息
    final errorMessage = ErrorUtils.extractMessage(state.error, fallback: l10n.networkError);

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, size: 64, color: theme.error),
            const SizedBox(height: 16),
            Text(
              errorMessage,
              style: AppTypography.titleMedium.copyWith(
                color: theme.textPrimary,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: () =>
                  ref.read(lessonDetailProvider(widget._lessonId).notifier).refresh(),
              icon: const Icon(Icons.refresh),
              label: Text(l10n.retry),
              style: ElevatedButton.styleFrom(
                backgroundColor: theme.primary,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetail(
    BuildContext context,
    WidgetRef ref,
    Lesson detail,
    AppThemeExtension theme,
    AppLocalizations l10n, {
    bool hasBottomButton = false,
  }) {
    // 无底部按钮时需要添加底部安全区域
    final bottomPadding = hasBottomButton
        ? 32.0
        : MediaQuery.of(context).viewPadding.bottom + 32;

    return RefreshIndicator(
      color: theme.primary,
      onRefresh: () async {
        await ref.read(lessonDetailProvider(widget._lessonId).notifier).refresh();
      },
      child: SingleChildScrollView(
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 录播课视频区域（仅录播课显示）
            if (detail.lessonType == LessonType.video)
              LessonVideoPlayerWidget(
                lesson: detail,
                autoPlay: true,
                overlay: const FullVideoPlayerOverlay(),
              ),

            // 课程详情卡片
            Padding(
              padding: const EdgeInsets.all(16),
              child: LessonDetailCard(detail: detail, theme: theme, l10n: l10n),
            ),

            // 附件列表（图文课、讨论课、作业显示）
            if (_shouldShowAttachments(detail))
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: LessonAttachmentsList(
                  attachments: detail.attachments,
                  theme: theme,
                ),
              ),

            // 作业提示区域（仅作业类型且学员显示）
            if (detail.lessonType == LessonType.assignment)
              _buildAssignmentHintSection(ref, detail, theme, l10n),

            SizedBox(height: bottomPadding),
          ],
        ),
      ),
    );
  }

  /// 作业提示区域（仅学员显示）
  Widget _buildAssignmentHintSection(
    WidgetRef ref,
    Lesson detail,
    AppThemeExtension theme,
    AppLocalizations l10n,
  ) {
    // 老师/大使/管理员不显示作业提示（与 LessonActionUtils.getDetailPageConfig 保持一致）
    final user = ref.watch(currentUserProvider);
    final isTeacherOrAdmin =
        (user?.isTeacher ?? false) || (user?.isAdmin ?? false) || (user?.isSeniorTeacher ?? false);
    if (isTeacherOrAdmin) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: theme.primary.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Icon(Icons.info_outline, color: theme.primary, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                l10n.goToChatToSubmit,
                style: TextStyle(color: theme.primary, fontSize: 13),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 交作业操作 - 跳转到班级群聊
  Future<void> _submitAssignment(
    BuildContext context,
    WidgetRef ref,
    Lesson detail,
  ) async {
    await ImNavigationService.openGroupChat(
      context: context,
      ref: ref,
      groupBareJid: detail.classBareJid,
      groupName: detail.className,
    );
  }

  bool _shouldShowAttachments(Lesson detail) {
    return (detail.lessonType == LessonType.text ||
            detail.lessonType == LessonType.discussion ||
            detail.lessonType == LessonType.assignment) &&
        detail.attachments.isNotEmpty;
  }
}
