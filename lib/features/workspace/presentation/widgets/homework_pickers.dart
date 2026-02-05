import 'package:flutter/material.dart';

import '../../../../core/core.dart';
import '../../../../shared/utils/timezone_utils.dart';
import '../../../../shared/widgets/overlay/bottom_sheet_title.dart';
import 'homework_form_widgets.dart';

/// 通用对象选择器底部弹窗
///
/// 支持 Course, Chapter, MemberInfo 等对象类型
class ObjectPickerBottomSheet<T> extends StatelessWidget {
  const ObjectPickerBottomSheet({
    super.key,
    required this.title,
    required this.items,
    required this.selectedId,
    required this.itemBuilder,
    required this.onSelect,
  });

  final String title;
  final List<T> items;
  final int? selectedId;
  final String Function(T) itemBuilder;
  final void Function(T) onSelect;

  /// 标题栏高度
  static const _titleBarHeight = 56.0;

  /// 每行高度 (ListTile 默认高度)
  static const _itemHeight = 56.0;

  /// 最少显示行数
  static const _minVisibleRows = 4;

  int? _getId(T item) {
    if (item is Course) return item.id;
    if (item is Chapter) return item.id;
    if (item is MemberInfo) return item.id;
    return null;
  }

  @override
  Widget build(BuildContext context) {
    // 最小高度：标题栏 + 4行
    final minHeight = _titleBarHeight + (_minVisibleRows * _itemHeight);

    return Container(
      constraints: BoxConstraints(
        minHeight: minHeight,
        maxHeight: MediaQuery.of(context).size.height * 0.6,
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          BottomSheetTitle(
            title: title,
            onClose: () => Navigator.pop(context),
          ),
          Flexible(
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: items.length,
              itemBuilder: (context, index) {
                final item = items[index];
                final isSelected = _getId(item) == selectedId;
                return ListTile(
                  title: Text(
                    itemBuilder(item),
                    style: const TextStyle(
                      fontSize: 15,
                      color: HomeworkFormColors.textDark,
                    ),
                  ),
                  trailing: isSelected
                      ? const Icon(
                          Icons.check,
                          color: HomeworkFormColors.primaryBlue,
                        )
                      : null,
                  onTap: () => onSelect(item),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// 字符串选择器底部弹窗
class StringPickerBottomSheet extends StatelessWidget {
  const StringPickerBottomSheet({
    super.key,
    required this.title,
    required this.items,
    required this.selectedItem,
    required this.onSelect,
  });

  final String title;
  final List<String> items;
  final String? selectedItem;
  final void Function(String) onSelect;

  /// 标题栏高度
  static const _titleBarHeight = 56.0;

  /// 每行高度 (ListTile 默认高度)
  static const _itemHeight = 56.0;

  /// 最少显示行数
  static const _minVisibleRows = 4;

  @override
  Widget build(BuildContext context) {
    // 最小高度：标题栏 + 4行
    final minHeight = _titleBarHeight + (_minVisibleRows * _itemHeight);

    return Container(
      constraints: BoxConstraints(minHeight: minHeight),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          BottomSheetTitle(
            title: title,
            onClose: () => Navigator.pop(context),
          ),
          ...items.map(
            (item) => ListTile(
              title: Text(
                item,
                style: const TextStyle(
                  fontSize: 15,
                  color: HomeworkFormColors.textDark,
                ),
              ),
              trailing: item == selectedItem
                  ? const Icon(
                      Icons.check,
                      color: HomeworkFormColors.primaryBlue,
                    )
                  : null,
              onTap: () => onSelect(item),
            ),
          ),
        ],
      ),
    );
  }
}

/// 时区选择器底部弹窗
class TimezonePickerBottomSheet extends StatelessWidget {
  const TimezonePickerBottomSheet({
    super.key,
    required this.title,
    required this.timezones,
    required this.selectedId,
    required this.onSelect,
  });

  final String title;
  final List<TimezoneInfo> timezones;
  final String? selectedId;
  final void Function(TimezoneInfo) onSelect;

  /// 标题栏高度
  static const _titleBarHeight = 56.0;

  /// 每行高度 (ListTile 默认高度)
  static const _itemHeight = 56.0;

  /// 最少显示行数
  static const _minVisibleRows = 4;

  @override
  Widget build(BuildContext context) {
    // 最小高度：标题栏 + 4行
    final minHeight = _titleBarHeight + (_minVisibleRows * _itemHeight);

    return Container(
      constraints: BoxConstraints(
        minHeight: minHeight,
        maxHeight: MediaQuery.of(context).size.height * 0.6,
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          BottomSheetTitle(
            title: title,
            onClose: () => Navigator.pop(context),
          ),
          Flexible(
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: timezones.length,
              itemBuilder: (context, index) {
                final timezone = timezones[index];
                final isSelected = timezone.id == selectedId;
                return ListTile(
                  title: Text(
                    timezone.displayName,
                    style: const TextStyle(
                      fontSize: 15,
                      color: HomeworkFormColors.textDark,
                    ),
                  ),
                  trailing: isSelected
                      ? const Icon(
                          Icons.check,
                          color: HomeworkFormColors.primaryBlue,
                        )
                      : null,
                  onTap: () => onSelect(timezone),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// 选择器辅助方法
class HomeworkPickerHelper {
  /// 显示课程选择器
  static void showCoursePicker({
    required BuildContext context,
    required List<Course> courses,
    required int? selectedId,
    required void Function(Course) onSelect,
  }) {
    final l10n = AppLocalizations.of(context);
    showModalBottomSheet(
      context: context,
      builder: (_) => ObjectPickerBottomSheet<Course>(
        title: l10n.selectCourse,
        items: courses,
        selectedId: selectedId,
        itemBuilder: (course) => course.name,
        onSelect: onSelect,
      ),
    );
  }

  /// 显示章节选择器
  static void showChapterPicker({
    required BuildContext context,
    required List<Chapter> chapters,
    required int? selectedId,
    required void Function(Chapter) onSelect,
  }) {
    final l10n = AppLocalizations.of(context);
    showModalBottomSheet(
      context: context,
      builder: (_) => ObjectPickerBottomSheet<Chapter>(
        title: l10n.selectChapter,
        items: chapters,
        selectedId: selectedId,
        itemBuilder: (chapter) => chapter.name,
        onSelect: onSelect,
      ),
    );
  }

  /// 显示老师选择器
  static void showTeacherPicker({
    required BuildContext context,
    required List<MemberInfo> teachers,
    required int? selectedId,
    required void Function(MemberInfo) onSelect,
  }) {
    final l10n = AppLocalizations.of(context);
    showModalBottomSheet(
      context: context,
      builder: (_) => ObjectPickerBottomSheet<MemberInfo>(
        title: l10n.selectTeacherTitle,
        items: teachers,
        selectedId: selectedId,
        itemBuilder: (teacher) => teacher.nickname,
        onSelect: onSelect,
      ),
    );
  }

  /// 显示时区选择器
  static void showTimezonePicker({
    required BuildContext context,
    required String title,
    required List<TimezoneInfo> timezones,
    required String? selectedId,
    required void Function(TimezoneInfo) onSelect,
  }) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => TimezonePickerBottomSheet(
        title: title,
        timezones: timezones,
        selectedId: selectedId,
        onSelect: onSelect,
      ),
    );
  }

  /// 选择日期时间
  static Future<DateTime?> selectDateTime({
    required BuildContext context,
    DateTime? initialDateTime,
  }) async {
    final date = await showDatePicker(
      context: context,
      initialDate: initialDateTime ?? DateTime.now(),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (date == null) return null;

    if (!context.mounted) return null;

    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.now(),
    );
    if (time == null) return null;

    return DateTime(date.year, date.month, date.day, time.hour, time.minute);
  }
}
