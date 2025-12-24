import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/core.dart';
import '../../../../shared/di/shared_dependency_injection.dart';

/// 班级列表状态
enum ClassListStatus { initial, loading, loaded, error }

/// 班级列表 State
class ClassListState {
  const ClassListState({
    required this.status,
    this.classes = const [],
    this.error,
  });

  final ClassListStatus status;
  final List<ClassInfo> classes;
  final String? error;

  bool get isLoading => status == ClassListStatus.loading;
  bool get isLoaded => status == ClassListStatus.loaded;
  bool get isError => status == ClassListStatus.error;
  bool get isEmpty => isLoaded && classes.isEmpty;
}

/// 班级列表 Provider
final classSelectorProvider =
    StateNotifierProvider.autoDispose<ClassSelectorNotifier, ClassListState>((ref) {
  return ClassSelectorNotifier(ref);
});

/// 班级列表 Notifier
class ClassSelectorNotifier extends StateNotifier<ClassListState> {
  ClassSelectorNotifier(this._ref)
      : super(const ClassListState(status: ClassListStatus.initial)) {
    loadClasses();
  }

  final Ref _ref;

  Future<void> loadClasses() async {
    try {
      if (!mounted) return;
      state = const ClassListState(status: ClassListStatus.loading);
      final classRepository = _ref.read(classRepositoryProvider);
      final classes = await classRepository.getClasses();
      if (!mounted) return;
      state = ClassListState(
        status: ClassListStatus.loaded,
        classes: classes,
      );
    } catch (e) {
      if (!mounted) return;
      state = ClassListState(
        status: ClassListStatus.error,
        error: e.toString(),
      );
    }
  }
}

/// 班级选择面板
///
/// 简洁的班级选择器：
/// - 点击班级项直接选中并关闭
/// - 点击蒙层区域关闭
/// - 最大显示 5 行，超过可滚动
///
/// [onClassSelected] 班级选择回调
/// [selectedClassId] 当前选中的班级ID
class ClassSelectorPanel extends ConsumerStatefulWidget {
  const ClassSelectorPanel({
    super.key,
    this.onClassSelected,
    this.selectedClassId,
  });

  /// 班级选择回调
  final void Function(ClassInfo classInfo)? onClassSelected;

  /// 当前选中的班级ID
  final int? selectedClassId;

  /// 显示为 BottomSheet
  static Future<ClassInfo?> show(
    BuildContext context, {
    int? selectedClassId,
  }) {
    return showModalBottomSheet<ClassInfo>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      isDismissible: true, // 点击蒙层关闭
      enableDrag: true,
      builder: (context) => ClassSelectorPanel(
        selectedClassId: selectedClassId,
        onClassSelected: (classInfo) {
          Navigator.pop(context, classInfo);
        },
      ),
    );
  }

  @override
  ConsumerState<ClassSelectorPanel> createState() => _ClassSelectorPanelState();
}

class _ClassSelectorPanelState extends ConsumerState<ClassSelectorPanel> {
  // Figma 设计稿颜色常量
  static const _textGray = Color(0xFF666666);
  static const _primaryBlue = Color(0xFF166FFF);
  static const _selectedBlue = Color(0xFF007AFF);
  static const _borderColor = Color(0xFFF2F2F2);

  /// 每行高度
  static const _itemHeight = 48.0;

  /// 拖拽指示器高度
  static const _dragHandleHeight = 20.0;

  /// 显示行数范围
  static const _minVisibleRows = 4;
  static const _maxVisibleRows = 5;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(classSelectorProvider);

    // 获取底部安全区域高度（backgroundColor: transparent 时 SafeArea 不生效）
    final bottomPadding = MediaQuery.of(context).viewPadding.bottom;

    // 根据班级数量计算面板高度，最少4项，最多5项
    final itemCount = state.classes.length.clamp(_minVisibleRows, _maxVisibleRows);
    final panelHeight = _dragHandleHeight + (itemCount * _itemHeight) + bottomPadding;

    return Container(
      height: panelHeight,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
      ),
      child: Column(
        children: [
          // 顶部拖拽指示器
          _buildDragHandle(),
          // 内容列表
          Expanded(
            child: _buildContent(context, state, l10n, bottomPadding),
          ),
        ],
      ),
    );
  }

  /// 顶部拖拽指示器
  Widget _buildDragHandle() {
    return Container(
      height: 20,
      alignment: Alignment.center,
      child: Container(
        width: 36,
        height: 4,
        decoration: BoxDecoration(
          color: Colors.grey[300],
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );
  }

  Widget _buildContent(
    BuildContext context,
    ClassListState state,
    AppLocalizations l10n,
    double bottomPadding,
  ) {
    if (state.isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: _primaryBlue),
      );
    }

    if (state.isError) {
      // 优先显示业务错误信息，否则显示网络错误
      final errorMessage = _extractErrorMessage(state.error) ?? l10n.networkError;
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 32, color: Colors.red),
            const SizedBox(height: 8),
            Text(errorMessage,
                style: const TextStyle(color: _textGray, fontSize: 14), textAlign: TextAlign.center),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () =>
                  ref.read(classSelectorProvider.notifier).loadClasses(),
              child: Text(l10n.retry),
            ),
          ],
        ),
      );
    }

    if (state.isEmpty) {
      return Center(
        child: Text(l10n.noClasses, style: const TextStyle(color: _textGray)),
      );
    }

    // 班级列表，点击直接选中并关闭
    return ListView.builder(
      padding: EdgeInsets.only(bottom: bottomPadding),
      itemCount: state.classes.length,
      itemBuilder: (context, index) {
        final classInfo = state.classes[index];
        return _buildClassItem(classInfo);
      },
    );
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

  /// 构建班级列表项 - 点击直接选中并关闭
  Widget _buildClassItem(ClassInfo classInfo) {
    final isSelected = classInfo.id == widget.selectedClassId;

    return InkWell(
      onTap: () {
        // 直接选中并关闭
        widget.onClassSelected?.call(classInfo);
      },
      child: Container(
        height: _itemHeight,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: const BoxDecoration(
          border: Border(
            bottom: BorderSide(color: _borderColor, width: 0.5),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                classInfo.name,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: isSelected ? FontWeight.w500 : FontWeight.w400,
                  color: isSelected ? _selectedBlue : _textGray,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (isSelected)
              const Icon(Icons.check, color: _selectedBlue, size: 20),
          ],
        ),
      ),
    );
  }
}
