import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/core.dart';
import '../../../../core/utils/error_utils.dart';
import '../../../../shared/di/shared_dependency_injection.dart';
import '../../../../shared/widgets/overlay/overlay.dart';
import '../../../home/presentation/pages/course_detail_page.dart';

/// 学生班级列表 Provider
final _studentClassListProvider =
    FutureProvider.autoDispose<List<ClassInfo>>((ref) async {
  final repository = ref.watch(classRepositoryProvider);
  return repository.getClasses();
});

/// 学生班级列表页面
///
/// 学生进入课程列表的入口页面：
/// 学生流程：工作台 → 课程列表 → 班级列表（本页面） → 课程列表 → 课程详情
///
/// 功能：
/// - 显示学生所属的班级列表
/// - 点击班级后跳转到该班级的课程列表
class StudentClassListPage extends ConsumerWidget {
  const StudentClassListPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = AppTheme.of(ref);
    final classListAsync = ref.watch(_studentClassListProvider);

    return Scaffold(
      backgroundColor: theme.background,
      appBar: AppBar(
        title: Text(
          AppLocalizations.of(context).classList,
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
        data: (classes) {
          if (classes.isEmpty) {
            return Center(
              child: Text(
                '暂无班级',
                style: AppTypography.bodyLarge.copyWith(color: theme.textSecondary),
              ),
            );
          }
          return RefreshIndicator(
            color: theme.primary,
            onRefresh: () async {
              ref.invalidate(_studentClassListProvider);
            },
            child: ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: classes.length,
              itemBuilder: (context, index) {
                final classInfo = classes[index];
                final isFirst = index == 0;
                final isLast = index == classes.length - 1;

                return _buildClassItem(
                  context: context,
                  theme: theme,
                  classInfo: classInfo,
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
        error: (error, stack) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            AppToast.error(context, '获取班级列表失败');
          });
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.error_outline, size: 48, color: theme.error),
                const SizedBox(height: 16),
                Text(
                  '加载失败',
                  style: AppTypography.bodyLarge.copyWith(color: theme.textSecondary),
                ),
                const SizedBox(height: 16),
                TextButton(
                  onPressed: () => ref.invalidate(_studentClassListProvider),
                  child: const Text('重试'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildClassItem({
    required BuildContext context,
    required AppThemeExtension theme,
    required ClassInfo classInfo,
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
                  builder: (_) => _StudentCourseListPage(classInfo: classInfo),
                ),
              );
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      classInfo.name,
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

/// 学生课程列表页面（从班级列表点击进入）
///
/// 流程：班级列表 → 课程列表（本页面） → 课程详情
/// API: GET /api/v1/classes/{classId}/courses
class _StudentCourseListPage extends ConsumerStatefulWidget {
  const _StudentCourseListPage({required this.classInfo});

  final ClassInfo classInfo;

  @override
  ConsumerState<_StudentCourseListPage> createState() => _StudentCourseListPageState();
}

class _StudentCourseListPageState extends ConsumerState<_StudentCourseListPage> {
  bool _isLoading = true;
  List<Course>? _courses;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadCourses();
  }

  Future<void> _loadCourses() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final repository = ref.read(classRepositoryProvider);
      final courses = await repository.getClassCourses(classId: widget.classInfo.id);
      if (mounted) {
        setState(() {
          _courses = courses;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = AppTheme.of(ref);
    final l10n = AppLocalizations.of(context);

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
      body: _buildContent(context, theme, l10n),
    );
  }

  Widget _buildContent(
    BuildContext context,
    AppThemeExtension theme,
    AppLocalizations l10n,
  ) {
    // 加载中
    if (_isLoading) {
      return Center(
        child: CircularProgressIndicator(color: theme.primary),
      );
    }

    // 错误状态
    if (_error != null) {
      final errorMessage = ErrorUtils.extractMessage(_error, fallback: l10n.networkError);
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline, size: 48, color: theme.error),
            const SizedBox(height: 16),
            Text(
              errorMessage,
              style: AppTypography.bodyLarge.copyWith(color: theme.textSecondary),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            TextButton(
              onPressed: _loadCourses,
              child: Text(l10n.retry),
            ),
          ],
        ),
      );
    }

    // 空状态
    if (_courses == null || _courses!.isEmpty) {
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
      onRefresh: _loadCourses,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _courses!.length,
        itemBuilder: (context, index) {
          final course = _courses![index];
          final isFirst = index == 0;
          final isLast = index == _courses!.length - 1;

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
