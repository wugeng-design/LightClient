import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/core.dart';
import 'class_course_list_page.dart';
import 'my_schedule_page.dart';
import 'student_class_list_page.dart';
import 'team_schedule_page.dart';

/// 课程列表菜单页面
///
/// 根据用户角色显示不同的内容：
/// - 学生：进入班级列表页面（StudentClassListPage），选择班级后进入课程列表
/// - 普通教师：只显示 A（我的课程表）
/// - 大使（高级教师）：A、B（教师课程表）、C（班级课程列表）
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

    debugPrint('📋 [CourseMenuPage] 角色: isStudent=$isStudent, isTeacher=$isTeacher, isAdmin=$isAdmin, isSeniorTeacher=$isSeniorTeacher');

    // 学生角色进入班级列表页面，选择班级后再进入课程列表
    if (isStudent && !isTeacher && !isAdmin && !isSeniorTeacher) {
      debugPrint('📋 [CourseMenuPage] 纯学生，跳转 StudentClassListPage');
      return const StudentClassListPage();
    }

    // 大使和管理员可以看到教师课程表和班级课程列表
    final showTeacherSchedule = isAdmin || isSeniorTeacher;
    // 只有大使和管理员可以看到班级课程列表
    final showClassCourseList = isAdmin || isSeniorTeacher;
    debugPrint('📋 [CourseMenuPage] 显示菜单: showTeacherSchedule=$showTeacherSchedule, showClassCourseList=$showClassCourseList');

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
                  // A. 我的课表
                  _buildIconButton(
                    context: context,
                    theme: theme,
                    imageAsset: 'assets/workspace_icons/my_schedule.png',
                    label: l10n.mySchedule,
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                            builder: (_) => const MySchedulePage()),
                      );
                    },
                  ),
                  // B. 教师课表（仅大使和管理员可见）
                  if (showTeacherSchedule)
                    _buildIconButton(
                      context: context,
                      theme: theme,
                      imageAsset: 'assets/workspace_icons/teacher_schedule.png',
                      label: l10n.teacherSchedule,
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                              builder: (_) => const TeamSchedulePage()),
                        );
                      },
                    ),
                  // C. 班级课表（仅大使和管理员可见）
                  if (showClassCourseList)
                    _buildIconButton(
                      context: context,
                      theme: theme,
                      imageAsset: 'assets/workspace_icons/class_schedule.png',
                      label: l10n.classSchedule,
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                              builder: (_) => const ClassCourseListPage()),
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
