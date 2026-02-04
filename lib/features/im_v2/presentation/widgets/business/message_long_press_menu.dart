import 'dart:async';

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
/// - 使用 Overlay 实现，不影响键盘焦点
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

  /// 每行最大按钮数
  static const int _maxItemsPerRow = 5;

  /// 行间距
  static const double _rowGap = 16.0;

  /// 显示长按菜单（使用 Overlay，不影响键盘）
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

    final completer = Completer<MessageMenuAction?>();
    late OverlayEntry overlayEntry;
    late _MenuOverlayState menuState;

    overlayEntry = OverlayEntry(
      builder: (context) => _MenuOverlay(
        message: message,
        isSentByMe: isSentByMe,
        tapPosition: position,
        hideReply: hideReply,
        onSelect: (action) {
          menuState.dismiss().then((_) {
            overlayEntry.remove();
            completer.complete(action);
          });
        },
        onStateCreated: (state) {
          menuState = state;
        },
      ),
    );

    Overlay.of(context).insert(overlayEntry);

    return completer.future;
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

/// 菜单 Overlay 组件
class _MenuOverlay extends StatefulWidget {
  const _MenuOverlay({
    required this.message,
    required this.isSentByMe,
    required this.tapPosition,
    required this.hideReply,
    required this.onSelect,
    required this.onStateCreated,
  });

  final chat_core.Message message;
  final bool isSentByMe;
  final Offset tapPosition;
  final bool hideReply;
  final void Function(MessageMenuAction?) onSelect;
  final void Function(_MenuOverlayState state) onStateCreated;

  @override
  State<_MenuOverlay> createState() => _MenuOverlayState();
}

class _MenuOverlayState extends State<_MenuOverlay>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;
  late Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    );
    _scaleAnimation = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutBack,
    );
    _fadeAnimation = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOut,
    );
    _controller.forward();
    widget.onStateCreated(this);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> dismiss() async {
    await _controller.reverse();
  }

  void _handleTapOutside() {
    widget.onSelect(null);
  }

  @override
  Widget build(BuildContext context) {
    final colors = ImDesignTokens.colorSchemeOf(context);
    final menuItems = _buildMenuItems(context, colors);
    final screenSize = MediaQuery.of(context).size;
    final safePadding = MediaQuery.of(context).padding;
    final viewInsets = MediaQuery.of(context).viewInsets;

    // 计算行数和每行项目数
    final itemCount = menuItems.length;
    final rowCount =
        (itemCount / MessageLongPressMenu._maxItemsPerRow).ceil();
    final itemsInFirstRow = itemCount > MessageLongPressMenu._maxItemsPerRow
        ? MessageLongPressMenu._maxItemsPerRow
        : itemCount;

    // 计算菜单尺寸
    final menuWidth = itemsInFirstRow *
            (MessageLongPressMenu._itemWidth + MessageLongPressMenu._itemGap) -
        MessageLongPressMenu._itemGap +
        32;

    final menuHeight = rowCount * MessageLongPressMenu._itemHeight +
        (rowCount - 1) * MessageLongPressMenu._rowGap +
        32 +
        6;

    // 计算可用屏幕高度（排除键盘）
    final availableHeight = screenSize.height - viewInsets.bottom;

    // 计算位置：优先显示在点击位置上方
    double left = widget.tapPosition.dx - menuWidth / 2;
    double top = widget.tapPosition.dy - menuHeight - 16;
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
      top = widget.tapPosition.dy + 16;
      showAbove = false;
    }

    // 下方也不够（考虑键盘），强制显示在屏幕中央可用区域
    if (top + menuHeight > availableHeight - safePadding.bottom - 8) {
      top = (availableHeight - menuHeight) / 2;
    }

    return Material(
      color: Colors.transparent,
      child: Stack(
        children: [
          // 半透明背景 + 点击关闭
          Positioned.fill(
            child: GestureDetector(
              onTap: _handleTapOutside,
              child: AnimatedBuilder(
                animation: _fadeAnimation,
                builder: (context, child) => ColoredBox(
                  color: Colors.black.withValues(alpha: 0.26 * _fadeAnimation.value),
                ),
              ),
            ),
          ),
          // 菜单
          Positioned(
            left: left,
            top: top,
            child: FadeTransition(
              opacity: _fadeAnimation,
              child: ScaleTransition(
                scale: _scaleAnimation,
                alignment:
                    showAbove ? Alignment.bottomCenter : Alignment.topCenter,
                child: _MenuCard(
                  items: menuItems,
                  colors: colors,
                  showAbove: showAbove,
                  onSelect: widget.onSelect,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<_MenuItemData> _buildMenuItems(
      BuildContext context, ImColorScheme colors) {
    final items = <_MenuItemData>[];
    final message = widget.message;
    final isSentByMe = widget.isSentByMe;
    final isFailed = message.status == chat_core.MessageStatus.error;
    final isRetracted = message.metadata?['isRetracted'] == true;

    // 复制（仅文本消息，非失败状态）
    if (message is chat_core.TextMessage && !isFailed) {
      items.add(_MenuItemData(
        iconPath: 'assets/images/icons/message_menu/ic_message_copy.svg',
        label: '复制',
        action: MessageMenuAction.copy,
        onTap: () {
          Clipboard.setData(ClipboardData(text: message.text));
          widget.onSelect(MessageMenuAction.copy);
        },
      ));
    }

    // 转发（非失败消息、非撤回消息）
    if (!isFailed && !isRetracted) {
      items.add(_MenuItemData(
        iconPath: 'assets/images/icons/message_menu/ic_message_forward.svg',
        label: '转发',
        action: MessageMenuAction.forward,
        onTap: () => widget.onSelect(MessageMenuAction.forward),
      ));
    }

    // 多选
    items.add(_MenuItemData(
      iconPath: 'assets/images/icons/message_menu/ic_message_multi_select.svg',
      label: '多选',
      action: MessageMenuAction.multiSelect,
      onTap: () => widget.onSelect(MessageMenuAction.multiSelect),
    ));

    // 引用/回复（非失败消息，且非公告群/系统通知）
    if (!isFailed && !widget.hideReply) {
      items.add(_MenuItemData(
        iconPath: 'assets/images/icons/message_menu/ic_message_quote.svg',
        label: '引用',
        action: MessageMenuAction.reply,
        onTap: () => widget.onSelect(MessageMenuAction.reply),
      ));
    }

    // 编辑（仅自己发送的文本消息，非失败状态，非撤回消息）
    if (isSentByMe &&
        message is chat_core.TextMessage &&
        !isFailed &&
        !isRetracted) {
      items.add(_MenuItemData(
        iconPath: 'assets/images/icons/message_menu/ic_message_edit.svg',
        label: '编辑',
        action: MessageMenuAction.edit,
        onTap: () => widget.onSelect(MessageMenuAction.edit),
      ));
    }

    // 撤回（仅自己发送的消息，2分钟内，非失败状态）
    if (isSentByMe &&
        !isFailed &&
        MessageLongPressMenu.canRetract(message)) {
      items.add(_MenuItemData(
        iconPath: 'assets/images/icons/message_menu/ic_message_retract.svg',
        label: '撤回',
        action: MessageMenuAction.retract,
        onTap: () => widget.onSelect(MessageMenuAction.retract),
      ));
    }

    // 删除
    items.add(_MenuItemData(
      iconPath: 'assets/images/icons/message_menu/ic_message_delete.svg',
      label: '删除',
      action: MessageMenuAction.delete,
      isDestructive: true,
      onTap: () => widget.onSelect(MessageMenuAction.delete),
    ));

    // 调试：复制消息详情（仅开发模式）
    assert(() {
      items.add(_MenuItemData(
        icon: Icons.bug_report_outlined,
        label: '调试',
        action: MessageMenuAction.debug,
        onTap: () => widget.onSelect(MessageMenuAction.debug),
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

  final String? iconPath;
  final IconData? icon;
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
    required this.onSelect,
  });

  final List<_MenuItemData> items;
  final ImColorScheme colors;
  final bool showAbove;
  final void Function(MessageMenuAction?) onSelect;

  @override
  Widget build(BuildContext context) {
    // 构建多行布局
    final rows = <List<_MenuItemData>>[];
    for (var i = 0; i < items.length; i += MessageLongPressMenu._maxItemsPerRow) {
      final end = (i + MessageLongPressMenu._maxItemsPerRow > items.length)
          ? items.length
          : i + MessageLongPressMenu._maxItemsPerRow;
      rows.add(items.sublist(i, end));
    }

    final menuContent = Container(
      decoration: BoxDecoration(
        color: const Color(0xFF222222),
        borderRadius: BorderRadius.circular(8),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            offset: const Offset(0, 4),
            blurRadius: 16,
            spreadRadius: 0,
          ),
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (int rowIndex = 0; rowIndex < rows.length; rowIndex++) ...[
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (int i = 0; i < rows[rowIndex].length; i++) ...[
                  _MenuItem(
                    data: rows[rowIndex][i],
                    colors: colors,
                  ),
                  if (i < rows[rowIndex].length - 1)
                    SizedBox(width: MessageLongPressMenu._itemGap),
                ],
              ],
            ),
            if (rowIndex < rows.length - 1)
              SizedBox(height: MessageLongPressMenu._rowGap),
          ],
        ],
      ),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!showAbove)
          Transform.rotate(
            angle: 3.14159,
            child: SvgPicture.asset(
              'assets/images/icons/message_menu/ic_menu_arrow.svg',
              width: 8,
              height: 6,
              colorFilter: const ColorFilter.mode(
                Color(0xFF222222),
                BlendMode.srcIn,
              ),
            ),
          ),
        menuContent,
        if (showAbove)
          SvgPicture.asset(
            'assets/images/icons/message_menu/ic_menu_arrow.svg',
            width: 8,
            height: 6,
            colorFilter: const ColorFilter.mode(
              Color(0xFF222222),
              BlendMode.srcIn,
            ),
          ),
      ],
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
    return GestureDetector(
      onTap: data.onTap,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: MessageLongPressMenu._itemWidth,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            if (data.iconPath != null)
              SvgPicture.asset(
                data.iconPath!,
                width: 24,
                height: 24,
                colorFilter: const ColorFilter.mode(
                  Color(0xFFFFFFFF),
                  BlendMode.srcIn,
                ),
              )
            else if (data.icon != null)
              Icon(
                data.icon,
                size: 24,
                color: const Color(0xFFFFFFFF),
              ),
            const SizedBox(height: 2),
            Text(
              data.label,
              style: const TextStyle(
                fontFamily: 'PingFang SC',
                fontSize: 12,
                fontWeight: FontWeight.w400,
                color: Color(0xFFFFFFFF),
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
  copy,
  edit,
  reply,
  forward,
  retract,
  delete,
  retry,
  multiSelect,
  debug,
}
