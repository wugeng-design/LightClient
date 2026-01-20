/// 时间分隔符辅助工具 (im_v2)
///
/// Phase 12: 聊天核心功能
/// 优化：微信风格 - 每隔5分钟显示一次时间分隔符
///
/// 功能:
/// - 在消息列表中插入时间分隔符（SystemMessage）
/// - 每隔指定时间间隔（默认5分钟）显示一次时间

import 'package:flutter_chat_core/flutter_chat_core.dart' as chat_core;
import 'time_formatter.dart';

class DateSeparatorHelper {
  /// 时间分隔间隔（微信风格：5分钟）
  static const Duration _separatorInterval = Duration(minutes: 5);

  /// 在消息列表中插入时间分隔符（微信风格）
  ///
  /// [messages] 原始消息列表（按时间升序排列：最老的在前，最新的在后）
  /// [currentUserId] 当前用户ID（用于创建SystemMessage）
  ///
  /// 返回插入了时间分隔符的新消息列表
  ///
  /// 规则：
  /// - 首条消息前显示时间
  /// - 与上一条消息间隔超过5分钟时显示时间
  /// - 跨天时显示完整日期
  static List<chat_core.Message> insertDateSeparators(
    List<chat_core.Message> messages,
    String currentUserId,
  ) {
    if (messages.isEmpty) return messages;

    final result = <chat_core.Message>[];
    DateTime? lastSeparatorTime;

    for (final message in messages) {
      final messageTime = message.createdAt;
      if (messageTime == null) {
        result.add(message);
        continue;
      }

      // 检查是否需要插入时间分隔符
      final needSeparator = _needTimeSeparator(lastSeparatorTime, messageTime);

      if (needSeparator) {
        // 创建时间分隔符（SystemMessage）
        final timeSeparator = chat_core.Message.system(
          id: 'time_separator_${messageTime.millisecondsSinceEpoch}',
          authorId: currentUserId,
          text: _formatTimeSeparator(messageTime),
          createdAt: messageTime,
        );
        result.add(timeSeparator);
        lastSeparatorTime = messageTime;
      }

      result.add(message);
    }

    return result;
  }

  /// 判断是否需要插入时间分隔符
  static bool _needTimeSeparator(DateTime? lastTime, DateTime currentTime) {
    // 首条消息，显示时间
    if (lastTime == null) return true;

    // 跨天，显示时间
    if (!isSameDay(lastTime, currentTime)) return true;

    // 间隔超过5分钟，显示时间
    final diff = currentTime.difference(lastTime);
    return diff >= _separatorInterval;
  }

  /// 格式化时间分隔符文本（微信风格）
  ///
  /// 显示规则：
  /// - 今天：14:30
  /// - 昨天：昨天 14:30
  /// - 本周：星期一 14:30
  /// - 今年：12月15日 14:30
  /// - 更早：2024年12月15日 14:30
  static String _formatTimeSeparator(DateTime dateTime) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final messageDate = DateTime(dateTime.year, dateTime.month, dateTime.day);
    final timeStr = TimeFormatter.formatTime(dateTime);

    if (messageDate == today) {
      // 今天只显示时间
      return timeStr;
    } else if (messageDate == yesterday) {
      return '昨天 $timeStr';
    } else if (today.difference(messageDate).inDays < 7) {
      return '${_getFullWeekday(dateTime.weekday)} $timeStr';
    } else if (dateTime.year == now.year) {
      return '${dateTime.month}月${dateTime.day}日 $timeStr';
    } else {
      return '${dateTime.year}年${dateTime.month}月${dateTime.day}日 $timeStr';
    }
  }

  static String _getFullWeekday(int weekday) {
    const weekdays = ['星期一', '星期二', '星期三', '星期四', '星期五', '星期六', '星期日'];
    return weekdays[weekday - 1];
  }

  /// 检查两个时间戳是否在同一天
  static bool isSameDay(DateTime? date1, DateTime? date2) {
    if (date1 == null || date2 == null) return false;
    return date1.year == date2.year &&
        date1.month == date2.month &&
        date1.day == date2.day;
  }
}
