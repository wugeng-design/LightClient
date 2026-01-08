import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/core.dart';
import '../../../../shared/di/shared_dependency_injection.dart';
import '../../domain/entities/teaching_schedule.dart';
import 'user_schedule_page.dart';

/// 教师列表 Provider
final _teachingStaffProvider =
    FutureProvider.autoDispose<TeachingStaffList>((ref) async {
  final repository = ref.watch(scheduleRepositoryProvider);
  return repository.getTeachingStaffList();
});

/// 教师课程表页面
///
/// 功能：
/// 1. 进入页面分三个区域（按字母排序）：
///    - 大使长列表（有亲自授课的管理员）
///    - 大使列表
///    - 教师列表
/// 2. 点击人员 → 进入该人员的任教课程表
class TeamSchedulePage extends ConsumerWidget {
  const TeamSchedulePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = AppTheme.of(ref);
    final l10n = AppLocalizations.of(context);
    final staffAsync = ref.watch(_teachingStaffProvider);

    return Scaffold(
      backgroundColor: theme.background,
      appBar: AppBar(
        title: Text(
          l10n.teacherSchedule,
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
      body: staffAsync.when(
        data: (staffList) => _buildContent(context, ref, staffList, theme, l10n),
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
    TeachingStaffList staffList,
    AppThemeExtension theme,
    AppLocalizations l10n,
  ) {
    if (staffList.isEmpty) {
      return _buildEmptyState(theme, l10n);
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 大使长区域（有授课的管理员）
          if (staffList.admins.isNotEmpty) ...[
            _buildSectionHeader(l10n.roleAdminTeaching, theme),
            const SizedBox(height: 8),
            _buildStaffList(context, staffList.admins, theme),
            const SizedBox(height: 20),
          ],
          // 大使区域
          if (staffList.seniorTeachers.isNotEmpty) ...[
            _buildSectionHeader(l10n.roleSeniorTeacher, theme),
            const SizedBox(height: 8),
            _buildStaffList(context, staffList.seniorTeachers, theme),
            const SizedBox(height: 20),
          ],
          // 教师区域
          if (staffList.teachers.isNotEmpty) ...[
            _buildSectionHeader(l10n.roleTeacher, theme),
            const SizedBox(height: 8),
            _buildStaffList(context, staffList.teachers, theme),
          ],
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title, AppThemeExtension theme) {
    return Text(
      title,
      style: AppTypography.titleMedium.copyWith(
        color: theme.textPrimary,
        fontWeight: FontWeight.w500,
      ),
    );
  }

  Widget _buildStaffList(
    BuildContext context,
    List<TeachingStaff> staffList,
    AppThemeExtension theme,
  ) {
    // 按名称字母排序
    final sortedList = List<TeachingStaff>.from(staffList)
      ..sort((a, b) => a.nickname.compareTo(b.nickname));

    return Container(
      decoration: BoxDecoration(
        color: theme.surface,
        borderRadius: BorderRadius.circular(8),
      ),
      child: ListView.separated(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: sortedList.length,
        separatorBuilder: (context, index) => Divider(
          height: 1,
          color: theme.border,
          indent: 56,
          endIndent: 12,
        ),
        itemBuilder: (context, index) {
          final staff = sortedList[index];
          final isFirst = index == 0;
          final isLast = index == sortedList.length - 1;
          return _buildStaffItem(context, staff, theme, isFirst: isFirst, isLast: isLast);
        },
      ),
    );
  }

  Widget _buildStaffItem(
    BuildContext context,
    TeachingStaff staff,
    AppThemeExtension theme, {
    required bool isFirst,
    required bool isLast,
  }) {
    return InkWell(
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => UserSchedulePage(
              userId: staff.id,
              userName: staff.nickname,
            ),
          ),
        );
      },
      borderRadius: BorderRadius.only(
        topLeft: isFirst ? const Radius.circular(8) : Radius.zero,
        topRight: isFirst ? const Radius.circular(8) : Radius.zero,
        bottomLeft: isLast ? const Radius.circular(8) : Radius.zero,
        bottomRight: isLast ? const Radius.circular(8) : Radius.zero,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        child: Row(
          children: [
            // 头像
            CircleAvatar(
              radius: 20,
              backgroundColor: theme.primary.withValues(alpha: 0.1),
              backgroundImage:
                  staff.avatar != null ? NetworkImage(staff.avatar!) : null,
              child: staff.avatar == null
                  ? Text(
                      staff.nickname.isNotEmpty
                          ? staff.nickname[0].toUpperCase()
                          : '?',
                      style: TextStyle(
                        color: theme.primary,
                        fontWeight: FontWeight.w500,
                      ),
                    )
                  : null,
            ),
            const SizedBox(width: 12),
            // 名称
            Expanded(
              child: Text(
                staff.nickname,
                style: AppTypography.bodyMedium.copyWith(
                  color: theme.textPrimary,
                ),
              ),
            ),
            Icon(Icons.chevron_right, color: theme.textSecondary, size: 20),
          ],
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
              Icons.people_outline,
              size: 64,
              color: theme.textSecondary,
            ),
            const SizedBox(height: 16),
            Text(
              l10n.noTeachingStaff,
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
              onPressed: () => ref.invalidate(_teachingStaffProvider),
              child: Text(l10n.retry),
            ),
          ],
        ),
      ),
    );
  }
}
