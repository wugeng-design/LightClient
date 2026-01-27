import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_chat_core/flutter_chat_core.dart' as chat_core;

import '../../theme/im_design_tokens.dart';

/// 消息长按菜单（微信风格）
///
/// 特点：
/// - 网格布局：图标在上，文字在下
/// - 智能定位：在消息上方或下方显示
/// - 弹性动画：缩放 + 淡入效果
/// - 每行最多 5 个按钮
///
/// 支持的操作：
/// - 复制（文本消息）
/// - 编辑（自己发送的文本消息）
/// - 回复
/// - 转发
/// - 撤回（自己发送的消息，2分钟内）
/// - 删除（本地删除）
/// - 重试（失败消息）
/// - 多选
class MessageLongPressMenu extends StatelessWidget {
  const MessageLongPressMenu({
    super.key,
    required this.message,
    required this.isSentByMe,
    required this.onCopy,
    required this.onReply,
    required this.onRetract,
    required this.onDelete,
  });

  final chat_core.Message message;
  final bool isSentByMe;
  final VoidCallback? onCopy;
  final VoidCallback? onReply;
  final VoidCallback? onRetract;
  final VoidCallback? onDelete;

  /// 每行按钮数量
  static const int _itemsPerRow = 5;

  /// 按钮尺寸
  static const double _itemWidth = 56.0;
  static const double _itemHeight = 60.0;

  /// 显示长按菜单
  ///
  /// [hideReply] - 是否隐藏回复按钮（公告群、系统通知场景使用）
  static Future<MessageMenuAction?> show({
    required BuildContext context,
    required chat_core.Message message,
    required bool isSentByMe,
    required Offset position,
    bool hideReply = false,
  }) async {
    // 触觉反馈
    HapticFeedback.mediumImpact();

    return Navigator.of(context).push<MessageMenuAction>(
      _MenuPopupRoute(
        message: message,
        isSentByMe: isSentByMe,
        tapPosition: position,
        hideReply: hideReply,
      ),
    );
  }

  /// 检查是否可以撤回（2分钟内）
  static bool canRetract(chat_core.Message message) {
    final createdAt = message.createdAt;
    if (createdAt == null) return false;
    final diff = DateTime.now().toUtc().difference(createdAt);
    return diff.inMinutes < 2;
  }

  @override
  Widget build(BuildContext context) {
    return const SizedBox.shrink();
  }
}

/// 自定义 PopupRoute，实现弹性动画
class _MenuPopupRoute extends PopupRoute<MessageMenuAction> {
  _MenuPopupRoute({
    required this.message,
    required this.isSentByMe,
    required this.tapPosition,
    this.hideReply = false,
  });

  final chat_core.Message message;
  final bool isSentByMe;
  final Offset tapPosition;
  final bool hideReply;

  @override
  Color? get barrierColor => Colors.black26;

  @override
  bool get barrierDismissible => true;

  @override
  String? get barrierLabel => 'Dismiss';

  @override
  Duration get transitionDuration => const Duration(milliseconds: 200);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 150);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    return _MenuPopup(
      message: message,
      isSentByMe: isSentByMe,
      tapPosition: tapPosition,
      animation: animation,
      hideReply: hideReply,
    );
  }
}

/// 菜单弹出层
class _MenuPopup extends StatelessWidget {
  const _MenuPopup({
    required this.message,
    required this.isSentByMe,
    required this.tapPosition,
    required this.animation,
    this.hideReply = false,
  });

  final chat_core.Message message;
  final bool isSentByMe;
  final Offset tapPosition;
  final Animation<double> animation;
  final bool hideReply;

  @override
  Widget build(BuildContext context) {
    final colors = ImDesignTokens.colorSchemeOf(context);
    final menuItems = _buildMenuItems(context, colors);
    final screenSize = MediaQuery.of(context).size;
    final safePadding = MediaQuery.of(context).padding;

    // 计算菜单尺寸
    final rowCount = (menuItems.length / MessageLongPressMenu._itemsPerRow).ceil();
    final itemsInFirstRow = menuItems.length >= MessageLongPressMenu._itemsPerRow
        ? MessageLongPressMenu._itemsPerRow
        : menuItems.length;
    final menuWidth = itemsInFirstRow * MessageLongPressMenu._itemWidth + 24; // padding
    final menuHeight = rowCount * MessageLongPressMenu._itemHeight + 20; // padding

    // 计算位置：优先显示在点击位置上方
    double left = tapPosition.dx - menuWidth / 2;
    double top = tapPosition.dy - menuHeight - 16;
    bool showAbove = true;

    // 左右边界检查
    const horizontalPadding = 12.0;
    if (left < horizontalPadding) {
      left = horizontalPadding;
    } else if (left + menuWidth > screenSize.width - horizontalPadding) {
      left = screenSize.width - menuWidth - horizontalPadding;
    }

    // 上方空间不够，显示在下方
    if (top < safePadding.top + 8) {
      top = tapPosition.dy + 16;
      showAbove = false;
    }

    // 下方也不够（理论上不会发生），强制显示在屏幕中央
    if (top + menuHeight > screenSize.height - safePadding.bottom - 8) {
      top = (screenSize.height - menuHeight) / 2;
    }

    // 动画
    final scaleAnimation = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutBack,
    );
    final fadeAnimation = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOut,
    );

    return Stack(
      children: [
        // 点击空白关闭
        Positioned.fill(
          child: GestureDetector(
            onTap: () => Navigator.of(context).pop(),
            behavior: HitTestBehavior.opaque,
          ),
        ),
        // 菜单
        Positioned(
          left: left,
          top: top,
          child: FadeTransition(
            opacity: fadeAnimation,
            child: ScaleTransition(
              scale: scaleAnimation,
              alignment: showAbove ? Alignment.bottomCenter : Alignment.topCenter,
              child: _MenuCard(
                items: menuItems,
                colors: colors,
              ),
            ),
          ),
        ),
      ],
    );
  }

  List<_MenuItemData> _buildMenuItems(BuildContext context, ImColorScheme colors) {
    final items = <_MenuItemData>[];
    final isFailed = message.status == chat_core.MessageStatus.error;
    final isRetracted = message.metadata?['isRetracted'] == true;

    // 复制（仅文本消息，非失败状态）
    if (message is chat_core.TextMessage && !isFailed) {
      items.add(_MenuItemData(
        icon: Icons.copy_outlined,
        label: '复制',
        action: MessageMenuAction.copy,
        onTap: () {
          final textMessage = message as chat_core.TextMessage;
          Clipboard.setData(ClipboardData(text: textMessage.text));
          Navigator.pop(context, MessageMenuAction.copy);
        },
      ));
    }

    // 转发（非失败消息、非撤回消息）
    if (!isFailed && !isRetracted) {
      items.add(_MenuItemData(
        icon: Icons.shortcut_outlined,
        label: '转发',
        action: MessageMenuAction.forward,
        onTap: () => Navigator.pop(context, MessageMenuAction.forward),
      ));
    }

    // 回复（非失败消息，且非公告群/系统通知）
    if (!isFailed && !hideReply) {
      items.add(_MenuItemData(
        icon: Icons.reply_outlined,
        label: '回复',
        action: MessageMenuAction.reply,
        onTap: () => Navigator.pop(context, MessageMenuAction.reply),
      ));
    }

    // 编辑（仅自己发送的文本消息，非失败、非撤回状态）
    if (isSentByMe && message is chat_core.TextMessage && !isFailed && !isRetracted) {
      items.add(_MenuItemData(
        icon: Icons.edit_outlined,
        label: '编辑',
        action: MessageMenuAction.edit,
        onTap: () => Navigator.pop(context, MessageMenuAction.edit),
      ));
    }

    // 撤回（仅自己发送的消息，2分钟内，非失败状态）
    if (isSentByMe && !isFailed && MessageLongPressMenu.canRetract(message)) {
      items.add(_MenuItemData(
        icon: Icons.undo_outlined,
        label: '撤回',
        action: MessageMenuAction.retract,
        onTap: () => Navigator.pop(context, MessageMenuAction.retract),
      ));
    }

    // 重试（仅失败消息）
    if (isFailed && isSentByMe) {
      items.add(_MenuItemData(
        icon: Icons.refresh_outlined,
        label: '重试',
        action: MessageMenuAction.retry,
        onTap: () => Navigator.pop(context, MessageMenuAction.retry),
      ));
    }

    // 多选
    items.add(_MenuItemData(
      icon: Icons.checklist_outlined,
      label: '多选',
      action: MessageMenuAction.multiSelect,
      onTap: () => Navigator.pop(context, MessageMenuAction.multiSelect),
    ));

    // 删除
    items.add(_MenuItemData(
      icon: Icons.delete_outline,
      label: '删除',
      action: MessageMenuAction.delete,
      isDestructive: true,
      onTap: () => Navigator.pop(context, MessageMenuAction.delete),
    ));

    // 调试：复制消息详情（仅开发模式）
    assert(() {
      items.add(_MenuItemData(
        icon: Icons.bug_report_outlined,
        label: '调试',
        action: MessageMenuAction.debug,
        onTap: () => Navigator.pop(context, MessageMenuAction.debug),
      ));
      return true;
    }());

    return items;
  }
}

/// 菜单项数据
class _MenuItemData {
  const _MenuItemData({
    required this.icon,
    required this.label,
    required this.action,
    required this.onTap,
    this.isDestructive = false,
  });

  final IconData icon;
  final String label;
  final MessageMenuAction action;
  final VoidCallback onTap;
  final bool isDestructive;
}

/// 菜单卡片
class _MenuCard extends StatelessWidget {
  const _MenuCard({
    required this.items,
    required this.colors,
  });

  final List<_MenuItemData> items;
  final ImColorScheme colors;

  @override
  Widget build(BuildContext context) {
    // 按行分组
    final rows = <List<_MenuItemData>>[];
    for (var i = 0; i < items.length; i += MessageLongPressMenu._itemsPerRow) {
      final end = (i + MessageLongPressMenu._itemsPerRow).clamp(0, items.length);
      rows.add(items.sublist(i, end));
    }

    // 第一行的按钮数量（用于保持所有行宽度一致，左对齐）
    final itemsInFirstRow = rows.isNotEmpty
        ? (items.length >= MessageLongPressMenu._itemsPerRow
            ? MessageLongPressMenu._itemsPerRow
            : items.length)
        : 0;

    return Material(
      color: Colors.transparent,
      child: Container(
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.12),
              offset: const Offset(0, 4),
              blurRadius: 16,
              spreadRadius: 0,
            ),
          ],
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: rows.map((row) => _buildRow(row, itemsInFirstRow)).toList(),
        ),
      ),
    );
  }

  Widget _buildRow(List<_MenuItemData> rowItems, int totalItemsInFirstRow) {
    // 左对齐：即使第二行只有少量按钮也靠左
    return SizedBox(
      width: totalItemsInFirstRow * MessageLongPressMenu._itemWidth,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.start,
        children: rowItems.map((item) => _MenuItem(
          data: item,
          colors: colors,
        )).toList(),
      ),
    );
  }
}

/// 菜单项（图标在上，文字在下）
class _MenuItem extends StatelessWidget {
  const _MenuItem({
    required this.data,
    required this.colors,
  });

  final _MenuItemData data;
  final ImColorScheme colors;

  @override
  Widget build(BuildContext context) {
    final color = data.isDestructive ? colors.error : colors.textPrimary;

    return InkWell(
      onTap: data.onTap,
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        width: MessageLongPressMenu._itemWidth,
        height: MessageLongPressMenu._itemHeight,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: colors.surfaceVariant.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                data.icon,
                size: 20,
                color: color,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              data.label,
              style: TextStyle(
                fontSize: 10,
                color: color,
                height: 1.2,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

/// 菜单操作类型
enum MessageMenuAction {
  /// 复制
  copy,

  /// 编辑（Phase 14: 消息编辑）
  edit,

  /// 回复
  reply,

  /// 转发
  forward,

  /// 撤回
  retract,

  /// 删除
  delete,

  /// 重试发送（仅失败消息）
  retry,

  /// Phase 21: 多选
  multiSelect,

  /// 调试：复制 ImMessage JSON
  debug,
}
