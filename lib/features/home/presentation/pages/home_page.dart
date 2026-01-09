import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/core.dart';
import '../../../../core/utils/error_utils.dart';
import '../../../../shared/widgets/overlay/app_toast.dart';
import '../../../im_v2/data/services/push/notification_permission_service.dart';
import '../../../workspace/presentation/pages/course_list_page.dart';
import '../widgets/lesson/lesson_card.dart';
import '../widgets/lesson/teacher_info.dart';
import '../providers/home_provider.dart';
import '../widgets/home_header.dart';
import '../widgets/lesson_action_button.dart';
import 'course_detail_page.dart';
import 'lesson_detail_page.dart';

/// 首页 - 显示课时列表
class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage> with WidgetsBindingObserver {
  /// 是否已检查过通知权限（避免重复弹窗）
  static bool _hasCheckedNotificationPermission = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    // 首次进入首页时检查通知权限
    if (!_hasCheckedNotificationPermission) {
      _hasCheckedNotificationPermission = true;
      // 延迟执行，确保页面已完全加载
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _checkNotificationPermission();
      });
    }
  }

  /// 检查通知权限，如果被拒绝则显示引导弹窗
  Future<void> _checkNotificationPermission() async {
    // 仅在 iOS/macOS/Android 上检查
    if (!Platform.isIOS && !Platform.isMacOS && !Platform.isAndroid) {
      return;
    }

    final status = await NotificationPermissionService.checkStatus();
    debugPrint('HomePage: 通知权限状态 = $status');

    // 如果权限被拒绝（包括 denied 和 permanentlyDenied），显示引导弹窗
    // macOS 上拒绝后可能返回 denied 而非 permanentlyDenied
    if (status == NotificationPermissionStatus.permanentlyDenied ||
        status == NotificationPermissionStatus.denied) {
      if (!mounted) return;

      debugPrint('HomePage: 通知权限被拒绝，显示引导弹窗');
      if (Platform.isMacOS) {
        await NotificationPermissionService.showMacOSPermissionGuideDialog(context);
      } else {
        await NotificationPermissionService.showPermissionGuideDialog(context);
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    // App 从后台恢复到前台时，更新日期并重置 Timer
    if (state == AppLifecycleState.resumed) {
      ref.read(homeProvider.notifier).onAppResumed();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = AppTheme.of(ref);
    final l10n = AppLocalizations.of(context);
    final homeState = ref.watch(homeProvider);

    return Scaffold(
      backgroundColor: theme.background,
      body: SafeArea(
        child: Column(
          children: [
            // 头部
            HomeHeader(
              onAllCoursesPressed: homeState.lessons.isNotEmpty
                  ? () {
                      final firstLesson = homeState.lessons.first;
                      Navigator.of(
                        context,
                      ).push(MaterialPageRoute(builder: (_) => CourseDetailPage(courseId: firstLesson.courseId)));
                    }
                  : null,
            ),

            // 内容区域
            Expanded(child: _buildContent(context, ref, homeState, theme, l10n)),
          ],
        ),
      ),
    );
  }

  Widget _buildContent(
    BuildContext context,
    WidgetRef ref,
    HomeState state,
    AppThemeExtension theme,
    AppLocalizations l10n,
  ) {
    if (state.isLoading) {
      return _buildLoading(theme, l10n);
    }

    if (state.isError) {
      return _buildError(ref, theme, l10n, state.error);
    }

    if (state.isEmpty) {
      return _buildEmpty(context, theme, l10n);
    }

    return _buildLessonList(context, ref, state.lessons, theme);
  }

  Widget _buildLoading(AppThemeExtension theme, AppLocalizations l10n) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircularProgressIndicator(color: theme.primary),
          const SizedBox(height: 16),
          Text(l10n.loading, style: AppTypography.bodyMedium.copyWith(color: theme.textSecondary)),
        ],
      ),
    );
  }

  Widget _buildError(WidgetRef ref, AppThemeExtension theme, AppLocalizations l10n, String? error) {
    // 使用 ErrorUtils 提取用户友好的错误消息
    // Release 模式会隐藏技术细节
    final errorMessage = ErrorUtils.extractMessage(error, fallback: l10n.networkError);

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
              style: AppTypography.titleMedium.copyWith(color: theme.textPrimary),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: () => ref.read(homeProvider.notifier).refresh(),
              icon: const Icon(Icons.refresh),
              label: Text(l10n.retry),
              style: ElevatedButton.styleFrom(backgroundColor: theme.primary, foregroundColor: Colors.white),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmpty(BuildContext context, AppThemeExtension theme, AppLocalizations l10n) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.inbox_outlined, size: 64, color: theme.textSecondary),
          const SizedBox(height: 16),
          Text(l10n.noData, style: AppTypography.titleMedium.copyWith(color: theme.textSecondary)),
        ],
      ),
    );
  }

  Widget _buildLessonList(BuildContext context, WidgetRef ref, List<Lesson> lessons, AppThemeExtension theme) {
    final l10n = AppLocalizations.of(context);

    return RefreshIndicator(
      onRefresh: () async {
        final error = await ref.read(homeProvider.notifier).refresh();
        // 如果有错误且有旧数据，显示 Toast 提示（旧数据已保留）
        if (error != null && context.mounted) {
          final message = ErrorUtils.extractMessage(error, fallback: l10n.networkError);
          AppToast.error(context, message);
        }
      },
      color: theme.primary,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemCount: lessons.length + 1, // +1 for footer
        separatorBuilder: (context, index) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          // 底部提示：始终导航到课程列表页
          if (index == lessons.length) {
            return _buildAllCoursesFooter(context, theme, l10n);
          }

          // 课节卡片
          final lesson = lessons[index];
          return _buildLessonCard(context, lesson);
        },
      ),
    );
  }

  Widget _buildAllCoursesFooter(BuildContext context, AppThemeExtension theme, AppLocalizations l10n) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: GestureDetector(
          onTap: () {
            // 底部 footer 始终导航到课程列表页
            Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CourseListPage()));
          },
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(l10n.homeViewAllCourses, style: AppTypography.bodyMedium.copyWith(color: theme.textSecondary)),
              const SizedBox(width: 4),
              Text(
                l10n.homeAllCourses,
                style: AppTypography.bodyMedium.copyWith(color: theme.primary, fontWeight: FontWeight.w500),
              ),
              const SizedBox(width: 4),
              Text(l10n.homeViewAllCoursesSuffix, style: AppTypography.bodyMedium.copyWith(color: theme.textSecondary)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLessonCard(BuildContext context, Lesson lesson) {
    final l10n = AppLocalizations.of(context);

    final startDateTime = DateTime.fromMillisecondsSinceEpoch(lesson.startTime * 1000);
    final endDateTime = DateTime.fromMillisecondsSinceEpoch(lesson.endTime * 1000);

    // 格式化日期和时间
    // 只有直播课和讨论课显示底部时间信息（因为有操作按钮）
    final (dateStr, timeInfo) = _formatLessonDateTime(
      context,
      startDateTime,
      endDateTime,
      lessonType: lesson.lessonType,
    );

    // 组合教师信息（显示大使和教师，不显示助教）
    // 只有直播、讨论、录播课程显示大使，图文课和作业课不显示大使
    final teachers = <TeacherInfoData>[];
    final showSeniorTeacher = lesson.lessonType == LessonType.live ||
        lesson.lessonType == LessonType.discussion ||
        lesson.lessonType == LessonType.video;
    final seniorTeacher = lesson.seniorTeacher;
    if (showSeniorTeacher && seniorTeacher != null) {
      teachers.add(
        TeacherInfoData(
          role: l10n.lessonRoleSeniorTeacher, // 大使
          name: seniorTeacher.nickname,
          avatarUrl: seniorTeacher.avatar,
        ),
      );
    }
    final teacher = lesson.teacher;
    if (teacher != null) {
      teachers.add(
        TeacherInfoData(
          role: l10n.lessonRoleTeacher, // 教师
          name: teacher.nickname,
          avatarUrl: teacher.avatar,
        ),
      );
    }

    // 所有课程类型都显示底部操作按钮
    return LessonCard(
      lessonType: lesson.lessonType,
      courseName: lesson.displayCourseName,
      lessonName: lesson.name,
      date: dateStr,
      timeInfo: timeInfo.isNotEmpty ? timeInfo : null,
      teachers: teachers,
      actionButton: LessonActionButton.forHomeCard(
        lessonType: lesson.lessonType,
        classBareJid: lesson.classBareJid,
        className: lesson.displayCourseName,
        startTime: lesson.startTime,
        endTime: lesson.endTime,
      ),
      onTap: () {
        Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (context) => LessonDetailPage.fromLesson(lesson: lesson)));
      },
    );
  }

  /// 格式化课程日期和时间
  /// 返回 (顶部日期字符串, 底部时间信息字符串)
  ///
  /// 规则：
  /// - 顶部日期：显示 "2025年M月D日" 格式
  /// - 底部时间信息（所有课程类型都显示）：
  ///   - 直播课/讨论课：
  ///     - 当天：显示 "今天 HH:mm-HH:mm"
  ///     - 明天：显示 "明天 HH:mm-HH:mm"
  ///     - 其他：显示 "M月D日 周X HH:mm-HH:mm"
  ///   - 其他课程类型（录播/图文/作业）：
  ///     - 当天：显示 "今天"
  ///     - 明天：显示 "明天"
  ///     - 其他：显示 "M月D日 周X"（不显示时间）
  (String, String) _formatLessonDateTime(
    BuildContext context,
    DateTime startDateTime,
    DateTime endDateTime, {
    required LessonType lessonType,
  }) {
    final l10n = AppLocalizations.of(context);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final targetDay = DateTime(startDateTime.year, startDateTime.month, startDateTime.day);
    final difference = targetDay.difference(today).inDays;

    // 顶部日期格式：2025年M月D日
    final topDateFormat = DateFormat('yyyy年M月d日');
    final dateStr = topDateFormat.format(startDateTime);

    // 只有直播课和讨论课显示具体时间
    final showTime = lessonType == LessonType.live || lessonType == LessonType.discussion;

    // 时间范围格式
    final timeFormat = DateFormat('HH:mm');
    final timeRange = '${timeFormat.format(startDateTime)}-${timeFormat.format(endDateTime)}';

    // 底部时间信息
    String timeInfo;
    if (difference == 0) {
      // 当天
      timeInfo = showTime ? '${l10n.today} $timeRange' : l10n.today;
    } else if (difference == 1) {
      // 明天
      timeInfo = showTime ? '明天 $timeRange' : '明天';
    } else {
      // 其他日期
      final monthDayFormat = DateFormat('M月d日');
      final dayOfWeek = _getWeekdayName(context, startDateTime.weekday);
      if (showTime) {
        timeInfo = '${monthDayFormat.format(startDateTime)} $dayOfWeek $timeRange';
      } else {
        timeInfo = '${monthDayFormat.format(startDateTime)} $dayOfWeek';
      }
    }

    return (dateStr, timeInfo);
  }

  /// 获取星期名称
  String _getWeekdayName(BuildContext context, int weekday) {
    final l10n = AppLocalizations.of(context);
    switch (weekday) {
      case DateTime.monday:
        return l10n.weekdayMonday;
      case DateTime.tuesday:
        return l10n.weekdayTuesday;
      case DateTime.wednesday:
        return l10n.weekdayWednesday;
      case DateTime.thursday:
        return l10n.weekdayThursday;
      case DateTime.friday:
        return l10n.weekdayFriday;
      case DateTime.saturday:
        return l10n.weekdaySaturday;
      case DateTime.sunday:
        return l10n.weekdaySunday;
      default:
        return '';
    }
  }
}
