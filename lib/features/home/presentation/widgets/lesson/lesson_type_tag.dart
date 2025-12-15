import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../../core/i18n/app_localizations.dart';
import '../../../../../core/themes/themes.dart';
import '../../../../../shared/domain/enums/lesson_type.dart';

/// 小节类型标签组件
///
/// 功能职责：
/// - 显示小节类型标签
/// - 支持4种小节类型不同颜色
/// - 支持 i18n 多语言
///
/// 设计规范：
/// - 字体：11px Regular
/// - 内边距：6px horizontal, 2px vertical
/// - 圆角：左下6px + 右上6px
/// - 文字颜色：白色
class LessonTypeTag extends ConsumerWidget {
  const LessonTypeTag({
    super.key,
    required this.type,
  });

  final LessonType type;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = AppTheme.of(ref);
    final l10n = AppLocalizations.of(context);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: _getColor(theme),
        borderRadius: const BorderRadius.only(
          bottomLeft: Radius.circular(6),
          topRight: Radius.circular(6),
        ),
      ),
      child: Text(
        _getLocalizedName(l10n),
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w400,
          color: theme.textOnPrimary,
          height: 1.2,
        ),
      ),
    );
  }

  /// 获取本地化的课程类型名称
  String _getLocalizedName(AppLocalizations l10n) {
    switch (type) {
      case LessonType.live:
        return l10n.lessonTypeLive;
      case LessonType.video:
        return l10n.lessonTypeVideo;
      case LessonType.text:
        return l10n.lessonTypeText;
      case LessonType.discussion:
        return l10n.lessonTypeDiscussion;
      case LessonType.assignment:
        return l10n.lessonTypeAssignment;
    }
  }

  Color _getColor(AppThemeExtension theme) {
    switch (type.themeColorKey) {
      case 'live':
        return theme.courseLive;
      case 'recorded':
        return theme.courseRecorded;
      case 'article':
        return theme.courseArticle;
      case 'assignment':
        return theme.courseAssignment;
      case 'discussion':
      default:
        return theme.courseDiscussion;
    }
  }
}
