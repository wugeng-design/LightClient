import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_localizations.dart';
import '../../theme/im_design_tokens.dart';

/// IM 时间标签组件
///
/// 功能:
/// - 显示微信风格的时间标签
/// - 自动格式化时间（相对时间/绝对时间）
/// - 接收 UTC 时间戳，内部自动转本地时区
///
/// 时间格式规则（会话列表）:
/// - 今天：14:30
/// - 昨天：昨天
/// - 本周：周一
/// - 本年：11/07
/// - 更早：2023/11/07
class ImTimeLabel extends StatelessWidget {
  const ImTimeLabel({
    super.key,
    required this.utcTime,
    this.style,
    this.format = TimeLabelFormat.conversation,
  });

  /// UTC 时间戳（内部自动转本地时区）
  final DateTime utcTime;

  /// 文本样式（可选）
  final TextStyle? style;

  /// 时间格式类型
  final TimeLabelFormat format;

  @override
  Widget build(BuildContext context) {
    final colors = ImDesignTokens.colorSchemeOf(context);
    final l10n = AppLocalizations.of(context);
    final localTime = utcTime.toLocal(); // 转本地时区
    final formatted = _formatTime(localTime, format, l10n);

    return Text(
      formatted,
      style: style ??
          TextStyle(
            fontSize: ImDesignTokens.fontSizeCaption,
            color: colors.textSecondary,
          ),
    );
  }

  /// 格式化时间
  String _formatTime(DateTime localTime, TimeLabelFormat format, AppLocalizations l10n) {
    switch (format) {
      case TimeLabelFormat.conversation:
        return _formatConversationTime(localTime, l10n);
      case TimeLabelFormat.detailed:
        return _formatDetailedTime(localTime, l10n);
      case TimeLabelFormat.relative:
        return _formatRelativeTime(localTime, l10n);
    }
  }

  /// 格式化会话列表时间（紧凑格式）
  ///
  /// - 今天：14:30
  /// - 昨天：昨天
  /// - 本周：周一
  /// - 本年：11/07
  /// - 更早：2023/11/07
  String _formatConversationTime(DateTime localTime, AppLocalizations l10n) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final messageDate =
        DateTime(localTime.year, localTime.month, localTime.day);

    if (messageDate == today) {
      // 今天：显示时间
      return _formatHourMinute(localTime);
    } else if (messageDate == yesterday) {
      // 昨天
      return l10n.yesterday;
    } else if (today.difference(messageDate).inDays < 7) {
      // 本周：周一
      return _getShortWeekday(localTime.weekday, l10n);
    } else if (localTime.year == now.year) {
      // 本年：11/07
      return _formatMonthDay(localTime);
    } else {
      // 更早：2023/11/07
      return _formatYearMonthDay(localTime);
    }
  }

  /// 格式化详细时间（完整格式）
  ///
  /// - 今天：今天 14:30
  /// - 昨天：昨天 14:30
  /// - 本周：周一 14:30
  /// - 本年：11/07 14:30
  /// - 更早：2023/11/07 14:30
  String _formatDetailedTime(DateTime localTime, AppLocalizations l10n) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final messageDate =
        DateTime(localTime.year, localTime.month, localTime.day);

    final time = _formatHourMinute(localTime);

    if (messageDate == today) {
      return '${l10n.today} $time';
    } else if (messageDate == yesterday) {
      return '${l10n.yesterday} $time';
    } else if (today.difference(messageDate).inDays < 7) {
      return '${_getShortWeekday(localTime.weekday, l10n)} $time';
    } else if (localTime.year == now.year) {
      return '${_formatMonthDay(localTime)} $time';
    } else {
      return '${_formatYearMonthDay(localTime)} $time';
    }
  }

  /// 格式化相对时间
  ///
  /// - 刚刚（< 1分钟）
  /// - 3分钟前（1-59分钟）
  /// - 1小时前（1-23小时）
  /// - 回退到会话列表格式
  String _formatRelativeTime(DateTime localTime, AppLocalizations l10n) {
    final now = DateTime.now();
    final difference = now.difference(localTime);

    if (difference.inSeconds < 60) {
      return l10n.justNow;
    } else if (difference.inMinutes < 60) {
      return '${difference.inMinutes}分钟前';
    } else if (difference.inHours < 24) {
      return '${difference.inHours}小时前';
    } else {
      // 超过 24 小时，回退到会话列表格式
      return _formatConversationTime(localTime, l10n);
    }
  }

  /// 格式化时分（HH:mm）
  String _formatHourMinute(DateTime dateTime) {
    final hour = dateTime.hour.toString().padLeft(2, '0');
    final minute = dateTime.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }

  /// 格式化月日（MM/DD）
  String _formatMonthDay(DateTime dateTime) {
    final month = dateTime.month.toString().padLeft(2, '0');
    final day = dateTime.day.toString().padLeft(2, '0');
    return '$month/$day';
  }

  /// 格式化年月日（YYYY/MM/DD）
  String _formatYearMonthDay(DateTime dateTime) {
    final year = dateTime.year.toString();
    final month = dateTime.month.toString().padLeft(2, '0');
    final day = dateTime.day.toString().padLeft(2, '0');
    return '$year/$month/$day';
  }

  /// 获取星期几简称（周一）
  String _getShortWeekday(int weekday, AppLocalizations l10n) {
    final weekdays = [
      l10n.weekdayMonday,
      l10n.weekdayTuesday,
      l10n.weekdayWednesday,
      l10n.weekdayThursday,
      l10n.weekdayFriday,
      l10n.weekdaySaturday,
      l10n.weekdaySunday,
    ];
    return weekdays[weekday - 1];
  }
}

/// 时间标签格式类型
enum TimeLabelFormat {
  /// 会话列表格式（紧凑）
  conversation,

  /// 详细格式（带时间）
  detailed,

  /// 相对时间格式（刚刚、X分钟前）
  relative,
}
