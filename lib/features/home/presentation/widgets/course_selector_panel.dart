import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/core.dart';
import '../../../../shared/di/shared_dependency_injection.dart';
import '../../../../shared/widgets/overlay/bottom_sheet_title.dart';

/// 课程列表状态
enum CourseListStatus { initial, loading, loaded, error }

/// 课程列表 State
class CourseListState {
  const CourseListState({
    required this.status,
    this.courses = const [],
    this.error,
  });

  final CourseListStatus status;
  final List<Course> courses;
  final String? error;

  bool get isLoading => status == CourseListStatus.loading;
  bool get isLoaded => status == CourseListStatus.loaded;
  bool get isError => status == CourseListStatus.error;
  bool get isEmpty => isLoaded && courses.isEmpty;
}

/// 课程列表 Provider
///
/// 使用 autoDispose 确保面板关闭时清理，避免用户切换后旧数据残留
final courseListProvider =
    StateNotifierProvider.autoDispose<CourseListNotifier, CourseListState>((ref) {
  return CourseListNotifier(ref);
});

/// 课程列表 Notifier
class CourseListNotifier extends StateNotifier<CourseListState> {
  CourseListNotifier(this._ref)
      : super(const CourseListState(status: CourseListStatus.initial)) {
    loadCourses();
  }

  final Ref _ref;

  Future<void> loadCourses() async {
    try {
      if (!mounted) return;
      state = const CourseListState(status: CourseListStatus.loading);
      final courseRepository = _ref.read(courseRepositoryProvider);
      final courses = await courseRepository.getCourses();
      if (!mounted) return;
      state = CourseListState(
        status: CourseListStatus.loaded,
        courses: courses,
      );
    } catch (e) {
      if (!mounted) return;
      state = CourseListState(
        status: CourseListStatus.error,
        error: e.toString(),
      );
    }
  }
}

/// 课程选择面板
///
/// 基于 Figma 设计稿 (1295:12461)
/// iOS Picker 风格的课程选择器
///
/// [onCourseSelected] 课程选择回调
/// [selectedCourseId] 当前选中的课程ID
class CourseSelectorPanel extends ConsumerStatefulWidget {
  const CourseSelectorPanel({
    super.key,
    this.onCourseSelected,
    this.selectedCourseId,
  });

  /// 课程选择回调（courseId）
  final void Function(int courseId)? onCourseSelected;

  /// 当前选中的课程ID
  final int? selectedCourseId;

  /// 显示为 BottomSheet
  static Future<void> show(
    BuildContext context, {
    void Function(int courseId)? onCourseSelected,
    int? selectedCourseId,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => CourseSelectorPanel(
        onCourseSelected: onCourseSelected,
        selectedCourseId: selectedCourseId,
      ),
    );
  }

  @override
  ConsumerState<CourseSelectorPanel> createState() =>
      _CourseSelectorPanelState();
}

class _CourseSelectorPanelState extends ConsumerState<CourseSelectorPanel> {
  // Figma 设计稿颜色常量 (1295:12461)
  static const _textDark = Color(0xFF222222);
  static const _textGray = Color(0xFF666666);
  static const _selectedBlue = Color(0xFF007AFF);
  static const _borderColor = Color(0xFFF2F2F2);

  // 显示的课程项数量范围
  static const _minVisibleItems = 4;
  static const _maxVisibleItems = 5;
  static const _titleBarHeight = 56.0;
  static const _itemHeight = 56.0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(courseListProvider);

    // 获取底部安全区域高度，确保不被导航栏遮挡
    final bottomPadding = MediaQuery.of(context).viewPadding.bottom;

    // 根据课程数量计算面板高度，最少4项，最多5项
    final itemCount = state.courses.length.clamp(_minVisibleItems, _maxVisibleItems);
    final panelHeight = _titleBarHeight + (itemCount * _itemHeight) + bottomPadding;

    return Container(
      height: panelHeight,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
      ),
      child: Column(
        children: [
          // 标题栏
          _buildTitleBar(context, l10n),

          // 内容列表（带滚动条）
          Expanded(
            child: _buildContent(context, state, l10n, bottomPadding),
          ),
        ],
      ),
    );
  }

  /// 构建标题栏 - 使用统一的 BottomSheetTitle 组件
  Widget _buildTitleBar(BuildContext context, AppLocalizations l10n) {
    return BottomSheetTitle(
      title: l10n.otherCourses,
      onClose: () => Navigator.pop(context),
    );
  }

  Widget _buildContent(
    BuildContext context,
    CourseListState state,
    AppLocalizations l10n,
    double bottomPadding,
  ) {
    if (state.isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: _selectedBlue),
      );
    }

    if (state.isError) {
      // 优先显示业务错误信息，否则显示网络错误
      final errorMessage = _extractErrorMessage(state.error) ?? l10n.networkError;
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 48, color: Colors.red),
            const SizedBox(height: 16),
            Text(errorMessage,
                style: const TextStyle(color: _textGray), textAlign: TextAlign.center),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () =>
                  ref.read(courseListProvider.notifier).loadCourses(),
              child: Text(l10n.retry),
            ),
          ],
        ),
      );
    }

    if (state.isEmpty) {
      return Center(
        child: Text(l10n.noData, style: const TextStyle(color: _textGray)),
      );
    }

    // 课程列表，超过5项时显示滚动条
    final showScrollbar = state.courses.length > _maxVisibleItems;

    final listView = ListView.builder(
      padding: EdgeInsets.only(bottom: bottomPadding),
      itemCount: state.courses.length,
      itemBuilder: (context, index) {
        final course = state.courses[index];
        return _buildCourseItem(course);
      },
    );

    if (showScrollbar) {
      return Scrollbar(
        thumbVisibility: true,
        thickness: 4,
        radius: const Radius.circular(2),
        child: listView,
      );
    }

    return listView;
  }

  /// 从异常信息中提取可显示的错误消息
  String? _extractErrorMessage(String? error) {
    if (error == null || error.isEmpty) return null;
    // 移除 "Exception: " 前缀
    if (error.startsWith('Exception: ')) {
      return error.substring('Exception: '.length);
    }
    return error;
  }

  /// 构建课程列表项 - 点击直接选中并关闭
  Widget _buildCourseItem(Course course) {
    final isSelected = course.id == widget.selectedCourseId;

    return GestureDetector(
      onTap: () {
        Navigator.pop(context);
        widget.onCourseSelected?.call(course.id);
      },
      child: Container(
        height: 56,
        decoration: const BoxDecoration(
          border: Border(
            bottom: BorderSide(color: _borderColor, width: 1),
          ),
        ),
        child: Center(
          child: Text(
            course.name,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w400,
              color: isSelected ? _selectedBlue : _textGray,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
    );
  }
}
