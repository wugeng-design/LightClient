import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_chat_core/flutter_chat_core.dart' as chat_core;
import 'package:flutter_svg/flutter_svg.dart';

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

  /// 按钮尺寸（Figma 设计稿）
  static const double _itemWidth = 32.0; // 图标+文字的整体宽度（考虑2个汉字，12px字体）
  static const double _itemHeight = 42.0; // 图标(24) + 间距(2) + 文字(16)

  /// 图标间距（Figma 设计稿：24px）
  static const double _itemGap = 24.0;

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

    // 计算菜单尺寸（Figma 设计稿：横向单行布局 + 箭头）
    // 宽度 = (图标宽度 + 间距) * 数量 - 最后一个间距 + 左右padding
    final menuWidth = menuItems.length * (MessageLongPressMenu._itemWidth + MessageLongPressMenu._itemGap)
        - MessageLongPressMenu._itemGap + 32; // padding: 16px * 2
    final menuHeight = MessageLongPressMenu._itemHeight + 32 + 6; // padding: 16px * 2 + 箭头: 6px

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
                showAbove: showAbove,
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
        iconPath: 'assets/images/icons/message_menu/ic_message_copy.svg',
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
        iconPath: 'assets/images/icons/message_menu/ic_message_forward.svg',
        label: '转发',
        action: MessageMenuAction.forward,
        onTap: () => Navigator.pop(context, MessageMenuAction.forward),
      ));
    }

    // 多选
    items.add(_MenuItemData(
      iconPath: 'assets/images/icons/message_menu/ic_message_multi_select.svg',
      label: '多选',
      action: MessageMenuAction.multiSelect,
      onTap: () => Navigator.pop(context, MessageMenuAction.multiSelect),
    ));

    // 引用/回复（非失败消息，且非公告群/系统通知）
    if (!isFailed && !hideReply) {
      items.add(_MenuItemData(
        iconPath: 'assets/images/icons/message_menu/ic_message_quote.svg',
        label: '引用',
        action: MessageMenuAction.reply,
        onTap: () => Navigator.pop(context, MessageMenuAction.reply),
      ));
    }

    // 编辑（仅自己发送的文本消息，非失败状态，非撤回消息）
    if (isSentByMe && message is chat_core.TextMessage && !isFailed && !isRetracted) {
      items.add(_MenuItemData(
        iconPath: 'assets/images/icons/message_menu/ic_message_edit.svg',
        label: '编辑',
        action: MessageMenuAction.edit,
        onTap: () => Navigator.pop(context, MessageMenuAction.edit),
      ));
    }

    // 撤回（仅自己发送的消息，2分钟内，非失败状态）
    if (isSentByMe && !isFailed && MessageLongPressMenu.canRetract(message)) {
      items.add(_MenuItemData(
        iconPath: 'assets/images/icons/message_menu/ic_message_retract.svg',
        label: '撤回',
        action: MessageMenuAction.retract,
        onTap: () => Navigator.pop(context, MessageMenuAction.retract),
      ));
    }

    // 删除
    items.add(_MenuItemData(
      iconPath: 'assets/images/icons/message_menu/ic_message_delete.svg',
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
    required this.label,
    required this.action,
    required this.onTap,
    this.iconPath,
    this.icon,
    this.isDestructive = false,
  });

  final String? iconPath; // SVG 图标路径
  final IconData? icon; // Material Icon（用于调试按钮）
  final String label;
  final MessageMenuAction action;
  final VoidCallback onTap;
  final bool isDestructive;
}

/// 菜单卡片（带指向消息的小箭头）
class _MenuCard extends StatelessWidget {
  const _MenuCard({
    required this.items,
    required this.colors,
    required this.showAbove,
  });

  final List<_MenuItemData> items;
  final ImColorScheme colors;
  final bool showAbove; // true: 菜单在消息上方，箭头朝下；false: 菜单在消息下方，箭头朝上

  @override
  Widget build(BuildContext context) {
    final menuContent = Container(
      decoration: BoxDecoration(
        color: const Color(0xFF222222), // Figma 设计稿背景色
        borderRadius: BorderRadius.circular(8), // Figma 设计稿：8px 圆角
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            offset: const Offset(0, 4),
            blurRadius: 16,
            spreadRadius: 0,
          ),
        ],
      ),
      padding: const EdgeInsets.all(16), // Figma 设计稿：16px padding
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (int i = 0; i < items.length; i++) ...[
            _MenuItem(
              data: items[i],
              colors: colors,
            ),
            if (i < items.length - 1)
              SizedBox(width: MessageLongPressMenu._itemGap), // Figma 设计稿：24px 间距
          ],
        ],
      ),
    );

    return Material(
      color: Colors.transparent,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 菜单在下方时，箭头朝上（旋转180度）
          if (!showAbove)
            Transform.rotate(
              angle: 3.14159, // 180度 = π
              child: SvgPicture.asset(
                'assets/images/icons/message_menu/ic_menu_arrow.svg',
                width: 8,
                height: 6,
                colorFilter: const ColorFilter.mode(
                  Color(0xFF222222), // 和菜单背景色一致
                  BlendMode.srcIn,
                ),
              ),
            ),
          menuContent,
          // 菜单在上方时，箭头朝下（默认方向）
          if (showAbove)
            SvgPicture.asset(
              'assets/images/icons/message_menu/ic_menu_arrow.svg',
              width: 8,
              height: 6,
              colorFilter: const ColorFilter.mode(
                Color(0xFF222222), // 和菜单背景色一致
                BlendMode.srcIn,
              ),
            ),
        ],
      ),
    );
  }
}

/// 菜单项（图标在上，文字在下）- Figma 设计稿样式
class _MenuItem extends StatelessWidget {
  const _MenuItem({
    required this.data,
    required this.colors,
  });

  final _MenuItemData data;
  final ImColorScheme colors;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: data.onTap,
      child: SizedBox(
        width: MessageLongPressMenu._itemWidth,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // 图标：24x24 SVG（Figma 设计稿）或 Material Icon（调试按钮）
            if (data.iconPath != null)
              SvgPicture.asset(
                data.iconPath!,
                width: 24,
                height: 24,
                colorFilter: const ColorFilter.mode(
                  Color(0xFFFFFFFF), // Figma 设计稿：白色图标
                  BlendMode.srcIn,
                ),
              )
            else if (data.icon != null)
              Icon(
                data.icon,
                size: 24,
                color: const Color(0xFFFFFFFF), // 白色图标
              ),
            const SizedBox(height: 2), // Figma 设计稿：2px 间距
            // 文字：12px 白色（Figma 设计稿）
            Text(
              data.label,
              style: const TextStyle(
                fontFamily: 'PingFang SC',
                fontSize: 12, // Figma 设计稿
                fontWeight: FontWeight.w400,
                color: Color(0xFFFFFFFF), // Figma 设计稿：白色文字
                height: 1.5,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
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
