import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/core.dart';
import 'class_monitor_learning_statistics_page.dart';
import 'course_menu_page.dart';
import 'create_homework_page.dart';
import 'feedback_list_page.dart';
import 'homework_list_page.dart';
import 'learning_statistics_page.dart';
import 'resource_center_page.dart';
import 'student_learning_statistics_page.dart';
import 'teaching_feedback_page.dart';

/// 工作台/学习页面
///
/// 基于 Figma 设计稿 (1294:12150)
///
/// 根据角色显示不同内容：
/// - 老师：分组图标按钮（学习统计、作业）
/// - 学生：空状态占位
class WorkspacePage extends ConsumerWidget {
  const WorkspacePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    debugPrint('📱 [WorkspacePage] BUILD');
    final theme = AppTheme.of(ref);
    final l10n = AppLocalizations.of(context);
    final user = ref.watch(currentUserProvider);
    final isTeacher = ref.watch(isTeacherProvider);
    final isAdmin = ref.watch(isAdminProvider);
    final isSeniorTeacher = ref.watch(isSeniorTeacherProvider);
    final isFinance = ref.watch(isFinanceProvider);
    final isOrgStaff = ref.watch(isOrgStaffProvider);

    // 调试日志：打印用户角色信息
    debugPrint('📱 [WorkspacePage] 用户角色: isTeacher=$isTeacher, isSeniorTeacher=$isSeniorTeacher, isAdmin=$isAdmin, isFinance=$isFinance, isOrgStaff=$isOrgStaff');
    debugPrint('📱 [WorkspacePage] 用户所有角色: ${user?.roles.map((r) => r.value).join(", ")}');

    // 管理员和高级教师（大使）显示查看反馈视图
    final showViewFeedback = isAdmin || isSeniorTeacher;

    // 判断是否显示"工作台"标题
    // 显示"学习"的角色：学员（student）、班长（classMonitor）
    // 其他所有角色显示"工作台"
    final showWorkspaceTitle = !user!.isStudent &&
        // ignore: deprecated_member_use
        !user.hasRole(UserRole.classMonitor);

    return Scaffold(
      backgroundColor: theme.background,
      appBar: AppBar(
        title: Text(
          showWorkspaceTitle ? l10n.tabWorkspace : l10n.tabStudy,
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
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(
            height: 1,
            color: theme.divider,
          ),
        ),
      ),
      body: isFinance || isOrgStaff
          ? _buildLimitedView(context, ref, theme, l10n)
          : (isTeacher || isSeniorTeacher || isAdmin)
              ? _buildTeacherView(context, ref, theme, l10n, showViewFeedback)
              : _buildStudentView(context, ref, theme, l10n, user),
    );
  }

  /// 受限视图 - 只显示资料中心（财务和机构员工）
  Widget _buildLimitedView(
    BuildContext context,
    WidgetRef ref,
    AppThemeExtension theme,
    AppLocalizations l10n,
  ) {
    return SingleChildScrollView(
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
            // 只显示资料中心按钮
            _buildIconButton(
              context: context,
              theme: theme,
              imageAsset: 'assets/workspace_icons/resource_center.png',
              label: l10n.workspaceResourceCenter,
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const ResourceCenterPage()),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  /// 老师视图 - Figma 设计：分组图标按钮
  Widget _buildTeacherView(
    BuildContext context,
    WidgetRef ref,
    AppThemeExtension theme,
    AppLocalizations l10n,
    bool showViewFeedback,
  ) {
    return SingleChildScrollView(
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
            // 按钮行（4个图标一行）
            Padding(
              padding: const EdgeInsets.only(bottom: 20),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _buildIconButton(
                    context: context,
                    theme: theme,
                    imageAsset: 'assets/workspace_icons/resource_center.png',
                    label: l10n.workspaceCourseList,
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const CourseMenuPage()),
                      );
                    },
                  ),
                  // 管理员/大使：查看反馈；普通教师：教学反馈
                  if (showViewFeedback)
                    _buildIconButton(
                      context: context,
                      theme: theme,
                      imageAsset: 'assets/workspace_icons/teaching_feedback.png',
                      label: l10n.workspaceViewFeedback,
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => const FeedbackListPage()),
                        );
                      },
                    )
                  else
                    _buildIconButton(
                      context: context,
                      theme: theme,
                      imageAsset: 'assets/workspace_icons/teaching_feedback.png',
                      label: l10n.workspaceTeachingFeedback,
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => const TeachingFeedbackPage()),
                        );
                      },
                    ),
                  // 资料中心按钮
                  _buildIconButton(
                    context: context,
                    theme: theme,
                    imageAsset: 'assets/workspace_icons/all_courses.png',
                    label: l10n.workspaceResourceCenter,
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const ResourceCenterPage()),
                      );
                    },
                  ),
                  // 学习统计按钮
                  _buildIconButton(
                    context: context,
                    theme: theme,
                    imageAsset: 'assets/workspace_icons/learning_statistics.png',
                    label: l10n.workspaceLearningStats,
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const LearningStatisticsPage()),
                      );
                    },
                  ),
                ],
              ),
            ),

            // 作业分组
            Text(
              l10n.workspaceHomeworkGroup,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w400,
                color: theme.textPrimary,
              ),
            ),
            const SizedBox(height: 16),
            // 作业按钮行
            Row(
              children: [
                _buildIconButton(
                  context: context,
                  theme: theme,
                  imageAsset: 'assets/workspace_icons/new_homework.png',
                  label: l10n.workspaceNewHomework,
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const CreateHomeworkPage()),
                    );
                  },
                ),
                const SizedBox(width: 12),
                _buildIconButton(
                  context: context,
                  theme: theme,
                  imageAsset: 'assets/workspace_icons/homework_list.png',
                  label: l10n.workspaceHomeworkList,
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const HomeworkListPage()),
                    );
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// 学生视图 - 课程列表入口
  Widget _buildStudentView(
    BuildContext context,
    WidgetRef ref,
    AppThemeExtension theme,
    AppLocalizations l10n,
    User user,
  ) {
    // 检查是否是班长角色
    // ignore: deprecated_member_use
    final isClassMonitor = user.hasRole(UserRole.classMonitor);
    return SingleChildScrollView(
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
            // 按钮行（4个图标一行）
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _buildIconButton(
                  context: context,
                  theme: theme,
                  imageAsset: 'assets/workspace_icons/resource_center.png',
                  label: l10n.workspaceCourseList,
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const CourseMenuPage()),
                    );
                  },
                ),
                // 教学反馈按钮
                _buildIconButton(
                  context: context,
                  theme: theme,
                  imageAsset: 'assets/workspace_icons/teaching_feedback.png',
                  label: l10n.workspaceTeachingFeedback,
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const TeachingFeedbackPage()),
                    );
                  },
                ),
                // 资料中心按钮
                _buildIconButton(
                  context: context,
                  theme: theme,
                  imageAsset: 'assets/workspace_icons/all_courses.png',
                  label: l10n.workspaceResourceCenter,
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const ResourceCenterPage()),
                    );
                  },
                ),
                // 学习统计按钮
                _buildIconButton(
                  context: context,
                  theme: theme,
                  imageAsset: 'assets/workspace_icons/learning_statistics.png',
                  label: l10n.workspaceLearningStats,
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => isClassMonitor
                            ? const ClassMonitorLearningStatisticsPage()
                            : const StudentLearningStatisticsPage(),
                      ),
                    );
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// 图标按钮 - Figma: 52x52 图标 + 12px 文字（适配4列布局）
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
        width: 60,
        child: Column(
          children: [
            // 52x52 图标（PNG）
            SizedBox(
              width: 52,
              height: 52,
              child: Image.asset(
                imageAsset,
                width: 52,
                height: 52,
                fit: BoxFit.contain,
              ),
            ),
            const SizedBox(height: 6),
            // 文字标签
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w400,
                color: theme.textPrimary,
              ),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
