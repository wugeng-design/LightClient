import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/core.dart';
import '../../../../shared/di/shared_dependency_injection.dart';
import '../../domain/entities/teaching_schedule.dart';
import 'user_schedule_page.dart';

/// 教学人员列表状态
class _TeachingStaffState {
  const _TeachingStaffState({
    this.seniorTeachers = const [],
    this.teachers = const [],
    this.seniorTeachersPage = 1,
    this.teachersPage = 1,
    this.seniorTeachersHasMore = true,
    this.teachersHasMore = true,
    this.isLoading = false,
    this.isLoadingMore = false,
    this.error,
  });

  final List<TeachingStaff> seniorTeachers;
  final List<TeachingStaff> teachers;
  final int seniorTeachersPage;
  final int teachersPage;
  final bool seniorTeachersHasMore;
  final bool teachersHasMore;
  final bool isLoading;
  final bool isLoadingMore;
  final String? error;

  bool get isEmpty => seniorTeachers.isEmpty && teachers.isEmpty;
  bool get hasMore => seniorTeachersHasMore || teachersHasMore;

  _TeachingStaffState copyWith({
    List<TeachingStaff>? seniorTeachers,
    List<TeachingStaff>? teachers,
    int? seniorTeachersPage,
    int? teachersPage,
    bool? seniorTeachersHasMore,
    bool? teachersHasMore,
    bool? isLoading,
    bool? isLoadingMore,
    String? error,
  }) {
    return _TeachingStaffState(
      seniorTeachers: seniorTeachers ?? this.seniorTeachers,
      teachers: teachers ?? this.teachers,
      seniorTeachersPage: seniorTeachersPage ?? this.seniorTeachersPage,
      teachersPage: teachersPage ?? this.teachersPage,
      seniorTeachersHasMore: seniorTeachersHasMore ?? this.seniorTeachersHasMore,
      teachersHasMore: teachersHasMore ?? this.teachersHasMore,
      isLoading: isLoading ?? this.isLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      error: error,
    );
  }
}

/// 教学人员列表 Notifier
class _TeachingStaffNotifier extends StateNotifier<_TeachingStaffState> {
  _TeachingStaffNotifier(this._ref) : super(const _TeachingStaffState());

  final Ref _ref;
  static const int _pageSize = 20;

  /// 初始加载 - 同时请求两个接口
  Future<void> load() async {
    if (state.isLoading) return;

    state = state.copyWith(isLoading: true, error: null);

    try {
      final repository = _ref.read(scheduleRepositoryProvider);

      // 同时请求两个 API
      final results = await Future.wait([
        repository.getSeniorTeachers(page: 1, pageSize: _pageSize),
        repository.getTeachers(page: 1, pageSize: _pageSize),
      ]);

      final seniorTeachersPage = results[0];
      final teachersPage = results[1];

      if (!mounted) return;

      state = _TeachingStaffState(
        seniorTeachers: seniorTeachersPage.items,
        teachers: teachersPage.items,
        seniorTeachersPage: 1,
        teachersPage: 1,
        seniorTeachersHasMore: seniorTeachersPage.hasMore,
        teachersHasMore: teachersPage.hasMore,
        isLoading: false,
      );
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(
        isLoading: false,
        error: e.toString(),
      );
    }
  }

  /// 下拉刷新 - 同时请求两个接口（如果某个接口已无更多数据则跳过）
  Future<void> refresh() async {
    // 刷新时重置状态，重新请求第一页
    state = const _TeachingStaffState(isLoading: true);

    try {
      final repository = _ref.read(scheduleRepositoryProvider);

      // 同时请求两个 API
      final results = await Future.wait([
        repository.getSeniorTeachers(page: 1, pageSize: _pageSize),
        repository.getTeachers(page: 1, pageSize: _pageSize),
      ]);

      final seniorTeachersPage = results[0];
      final teachersPage = results[1];

      if (!mounted) return;

      state = _TeachingStaffState(
        seniorTeachers: seniorTeachersPage.items,
        teachers: teachersPage.items,
        seniorTeachersPage: 1,
        teachersPage: 1,
        seniorTeachersHasMore: seniorTeachersPage.hasMore,
        teachersHasMore: teachersPage.hasMore,
        isLoading: false,
      );
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(
        isLoading: false,
        error: e.toString(),
      );
    }
  }

  /// 加载更多 - 只请求还有更多数据的接口
  Future<void> loadMore() async {
    if (state.isLoadingMore || !state.hasMore) return;

    state = state.copyWith(isLoadingMore: true);

    try {
      final repository = _ref.read(scheduleRepositoryProvider);
      final futures = <Future<TeachingStaffPage>>[];
      final futureTypes = <String>[]; // 用于标记是哪个接口

      // 只请求还有更多数据的接口
      if (state.seniorTeachersHasMore) {
        futures.add(repository.getSeniorTeachers(
          page: state.seniorTeachersPage + 1,
          pageSize: _pageSize,
        ));
        futureTypes.add('senior');
      }
      if (state.teachersHasMore) {
        futures.add(repository.getTeachers(
          page: state.teachersPage + 1,
          pageSize: _pageSize,
        ));
        futureTypes.add('teacher');
      }

      if (futures.isEmpty) {
        state = state.copyWith(isLoadingMore: false);
        return;
      }

      final results = await Future.wait(futures);

      if (!mounted) return;

      var newSeniorTeachers = state.seniorTeachers;
      var newTeachers = state.teachers;
      var newSeniorTeachersPage = state.seniorTeachersPage;
      var newTeachersPage = state.teachersPage;
      var newSeniorTeachersHasMore = state.seniorTeachersHasMore;
      var newTeachersHasMore = state.teachersHasMore;

      for (var i = 0; i < results.length; i++) {
        final result = results[i];
        final type = futureTypes[i];

        if (type == 'senior') {
          newSeniorTeachers = [...newSeniorTeachers, ...result.items];
          newSeniorTeachersPage = state.seniorTeachersPage + 1;
          newSeniorTeachersHasMore = result.hasMore;
        } else {
          newTeachers = [...newTeachers, ...result.items];
          newTeachersPage = state.teachersPage + 1;
          newTeachersHasMore = result.hasMore;
        }
      }

      state = state.copyWith(
        seniorTeachers: newSeniorTeachers,
        teachers: newTeachers,
        seniorTeachersPage: newSeniorTeachersPage,
        teachersPage: newTeachersPage,
        seniorTeachersHasMore: newSeniorTeachersHasMore,
        teachersHasMore: newTeachersHasMore,
        isLoadingMore: false,
      );
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(
        isLoadingMore: false,
        error: e.toString(),
      );
    }
  }
}

/// 教学人员列表 Provider
final _teachingStaffProvider =
    StateNotifierProvider.autoDispose<_TeachingStaffNotifier, _TeachingStaffState>(
        (ref) {
  final notifier = _TeachingStaffNotifier(ref);
  // 初始加载
  notifier.load();
  return notifier;
});

/// 教师课程表页面
///
/// 功能：
/// 1. 进入页面分两个区域（按字母排序）：
///    - 大使列表（API 1.2）
///    - 教师列表（API 1.3）
/// 2. 点击人员 → 进入该人员的授课课程表
/// 3. 下拉刷新同时请求两个接口
/// 4. 上拉加载更多（只请求还有数据的接口）
///
/// API:
/// - GET /api/v1/classes/members/senior-teachers (1.2)
/// - GET /api/v1/classes/members/teachers (1.3)
class TeamSchedulePage extends ConsumerWidget {
  const TeamSchedulePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = AppTheme.of(ref);
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(_teachingStaffProvider);

    return Scaffold(
      backgroundColor: theme.background,
      appBar: AppBar(
        title: Text(
          '教师课程表', // TODO: Add to l10n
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
      body: _buildBody(context, ref, state, theme, l10n),
    );
  }

  Widget _buildBody(
    BuildContext context,
    WidgetRef ref,
    _TeachingStaffState state,
    AppThemeExtension theme,
    AppLocalizations l10n,
  ) {
    // 初始加载中
    if (state.isLoading && state.isEmpty) {
      return Center(
        child: CircularProgressIndicator(color: theme.primary),
      );
    }

    // 错误状态
    if (state.error != null && state.isEmpty) {
      return _buildErrorState(context, ref, state.error!, theme, l10n);
    }

    // 空状态
    if (!state.isLoading && state.isEmpty) {
      return _buildEmptyState(theme, l10n);
    }

    // 列表内容
    return RefreshIndicator(
      color: theme.primary,
      onRefresh: () => ref.read(_teachingStaffProvider.notifier).refresh(),
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          // 滚动到底部时加载更多
          if (notification is ScrollEndNotification &&
              notification.metrics.extentAfter < 200 &&
              state.hasMore &&
              !state.isLoadingMore) {
            ref.read(_teachingStaffProvider.notifier).loadMore();
          }
          return false;
        },
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 大使区域
              if (state.seniorTeachers.isNotEmpty) ...[
                _buildSectionHeader(l10n.lessonRoleSeniorTeacher, theme),
                const SizedBox(height: 8),
                _buildStaffList(context, state.seniorTeachers, theme),
                const SizedBox(height: 20),
              ],
              // 教师区域
              if (state.teachers.isNotEmpty) ...[
                _buildSectionHeader(l10n.lessonRoleTeacher, theme),
                const SizedBox(height: 8),
                _buildStaffList(context, state.teachers, theme),
              ],
              // 加载更多指示器
              if (state.isLoadingMore)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Center(
                    child: CircularProgressIndicator(
                      color: theme.primary,
                      strokeWidth: 2,
                    ),
                  ),
                ),
              // 没有更多数据提示
              if (!state.hasMore && !state.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Center(
                    child: Text(
                      '没有更多数据',
                      style: TextStyle(
                        fontSize: 14,
                        color: theme.textSecondary,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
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
              userId: staff.userId,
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
              '暂无教学人员',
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
    String error,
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
              onPressed: () => ref.read(_teachingStaffProvider.notifier).load(),
              child: Text(l10n.retry),
            ),
          ],
        ),
      ),
    );
  }
}
