/// 日期分隔符辅助工具 (im_v2)
///
/// Phase 12: 聊天核心功能
///
/// 功能:
/// - 在消息列表中插入日期分隔符（SystemMessage）
/// - 检测日期变化，自动添加分隔线

import 'package:flutter_chat_core/flutter_chat_core.dart' as chat_core;
import 'time_formatter.dart';

class DateSeparatorHelper {
  /// 在消息列表中插入日期分隔符
  ///
  /// [messages] 原始消息列表（按时间升序排列：最老的在前，最新的在后）
  /// [currentUserId] 当前用户ID（用于创建SystemMessage）
  ///
  /// 返回插入了日期分隔符的新消息列表
  static List<chat_core.Message> insertDateSeparators(
    List<chat_core.Message> messages,
    String currentUserId,
  ) {
    if (messages.isEmpty) return messages;

    final result = <chat_core.Message>[];
    DateTime? lastDate;

    for (final message in messages) {
      final messageTime = message.createdAt;
      if (messageTime == null) {
        result.add(message);
        continue;
      }

      // 提取日期部分（忽略时间）
      final messageDate = DateTime(
        messageTime.year,
        messageTime.month,
        messageTime.day,
      );

      // 检查是否需要插入日期分隔符
      if (lastDate == null || messageDate != lastDate) {
        // 创建日期分隔符（SystemMessage）
        final dateSeparator = chat_core.Message.system(
          id: 'date_separator_${messageDate.millisecondsSinceEpoch}',
          authorId: currentUserId,
          text: TimeFormatter.formatDateSeparator(messageTime),
          createdAt: messageTime,
        );
        result.add(dateSeparator);
        lastDate = messageDate;
      }

      result.add(message);
    }

    return result;
  }

  /// 检查两个时间戳是否在同一天
  static bool isSameDay(DateTime? date1, DateTime? date2) {
    if (date1 == null || date2 == null) return false;
    return date1.year == date2.year &&
        date1.month == date2.month &&
        date1.day == date2.day;
  }
}
