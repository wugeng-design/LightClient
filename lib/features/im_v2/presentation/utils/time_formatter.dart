/// 时间格式化工具 (im_v2)
///
/// Phase 12: 聊天核心功能
///
/// 功能:
/// - 格式化消息时间
/// - 格式化日期分隔符

import '../../../../core/i18n/app_localizations.dart';

class TimeFormatter {
  /// 格式化消息时间（用于聊天列表 - 紧凑格式）
  ///
  /// 显示规则：
  /// - 今天：14:30
  /// - 昨天：昨天
  /// - 本周：周一
  /// - 更早：11/07
  static String formatMessageTime(DateTime dateTime, {AppLocalizations? l10n}) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final messageDate = DateTime(dateTime.year, dateTime.month, dateTime.day);

    if (messageDate == today) {
      return formatTime(dateTime);
    } else if (messageDate == yesterday) {
      return l10n?.yesterday ?? '昨天';
    } else if (today.difference(messageDate).inDays < 7) {
      return _getShortWeekday(dateTime.weekday, l10n: l10n);
    } else if (dateTime.year == now.year) {
      return _formatMonthDay(dateTime);
    } else {
      return _formatFullDate(dateTime);
    }
  }

  /// 格式化时间（HH:mm）
  static String formatTime(DateTime timestamp) {
    final hour = timestamp.hour.toString().padLeft(2, '0');
    final minute = timestamp.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }

  /// 格式化日期分隔符
  ///
  /// 显示规则：
  /// - 今天：今天
  /// - 昨天：昨天
  /// - 本周：星期一
  /// - 今年：12月15日
  /// - 更早：2024年12月15日
  static String formatDateSeparator(DateTime dateTime, {AppLocalizations? l10n}) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final messageDate = DateTime(dateTime.year, dateTime.month, dateTime.day);

    if (messageDate == today) {
      return l10n?.today ?? '今天';
    } else if (messageDate == yesterday) {
      return l10n?.yesterday ?? '昨天';
    } else if (today.difference(messageDate).inDays < 7) {
      return _getFullWeekday(dateTime.weekday, l10n: l10n);
    } else if (dateTime.year == now.year) {
      return '${dateTime.month}月${dateTime.day}日';
    } else {
      return '${dateTime.year}年${dateTime.month}月${dateTime.day}日';
    }
  }

  static String _formatMonthDay(DateTime dateTime) {
    final month = dateTime.month.toString().padLeft(2, '0');
    final day = dateTime.day.toString().padLeft(2, '0');
    return '$month/$day';
  }

  static String _formatFullDate(DateTime dateTime) {
    final year = dateTime.year.toString();
    final month = dateTime.month.toString().padLeft(2, '0');
    final day = dateTime.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }

  static String _getShortWeekday(int weekday, {AppLocalizations? l10n}) {
    if (l10n != null) {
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
    const weekdays = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
    return weekdays[weekday - 1];
  }

  static String _getFullWeekday(int weekday, {AppLocalizations? l10n}) {
    if (l10n != null) {
      // For full weekday, use the same as short in English context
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
    const weekdays = ['星期一', '星期二', '星期三', '星期四', '星期五', '星期六', '星期日'];
    return weekdays[weekday - 1];
  }
}
