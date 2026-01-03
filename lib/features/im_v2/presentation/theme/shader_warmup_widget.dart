/// Shader 预热组件
///
/// 在 Offstage 中渲染各种消息气泡类型，预编译 GPU shader
/// 避免首次进入聊天页时因 shader 编译导致的卡顿
///
/// 使用方式：
/// ```dart
/// Offstage(
///   offstage: true,
///   child: ShaderWarmupWidget(colors: colors),
/// )
/// ```
import 'package:flutter/material.dart';

import 'im_design_tokens.dart';
import 'message_styles.dart';

/// Shader 预热组件
///
/// 渲染各种消息气泡的基本形状，触发 shader 编译：
/// - 圆角矩形（消息气泡）
/// - 带边框的圆角矩形（引用区域）
/// - 文本渲染
/// - 图标渲染
class ShaderWarmupWidget extends StatelessWidget {
  const ShaderWarmupWidget({
    super.key,
    required this.colors,
  });

  final ImColorScheme colors;

  @override
  Widget build(BuildContext context) {
    // 使用 RepaintBoundary 隔离，避免影响其他渲染
    return RepaintBoundary(
      child: SizedBox(
        width: 300,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // 发送消息气泡
            _buildSentBubble(),
            // 接收消息气泡
            _buildReceivedBubble(),
            // 引用区域
            _buildQuoteArea(),
            // 系统消息
            _buildSystemMessage(),
            // 图标（状态指示器）
            _buildStatusIcons(),
          ],
        ),
      ),
    );
  }

  /// 发送消息气泡（绿色圆角矩形 + 白色文字）
  Widget _buildSentBubble() {
    return Container(
      constraints: MessageStyles.bubbleConstraints,
      padding: MessageStyles.bubblePadding,
      decoration: MessageStyles.bubble(colors.messageBubbleSent),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '预热文本消息',
            style: MessageStyles.bodyText(colors.onPrimary),
          ),
          const SizedBox(height: 4),
          Text(
            '12:00',
            style: MessageStyles.timeText(
              colors.onPrimary.withValues(alpha: 0.7),
            ),
          ),
        ],
      ),
    );
  }

  /// 接收消息气泡（白色圆角矩形 + 黑色文字）
  Widget _buildReceivedBubble() {
    return Container(
      constraints: MessageStyles.bubbleConstraints,
      padding: MessageStyles.bubblePadding,
      decoration: MessageStyles.bubble(colors.messageBubbleReceived),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '预热文本消息',
            style: MessageStyles.bodyText(colors.textPrimary),
          ),
          const SizedBox(height: 4),
          Text(
            '12:00',
            style: MessageStyles.timeText(colors.textSecondary),
          ),
        ],
      ),
    );
  }

  /// 引用区域（带左边框的圆角矩形）
  Widget _buildQuoteArea() {
    return Container(
      margin: MessageStyles.quoteMargin,
      padding: MessageStyles.quotePadding,
      decoration: MessageStyles.quote(colors.surfaceVariant, colors.primary),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '发送者',
            style: MessageStyles.senderName(colors.primary),
          ),
          const SizedBox(height: 2),
          Text(
            '引用内容预热',
            style: MessageStyles.quoteBody(colors.textSecondary),
          ),
        ],
      ),
    );
  }

  /// 系统消息（半透明圆角矩形）
  Widget _buildSystemMessage() {
    return Container(
      padding: MessageStyles.systemMessageInnerPadding,
      decoration: MessageStyles.systemMessage(
        colors.surfaceVariant.withValues(alpha: 0.5),
      ),
      child: Text(
        '系统消息预热',
        style: MessageStyles.systemText(colors.textSecondary),
      ),
    );
  }

  /// 状态图标
  Widget _buildStatusIcons() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // 发送中
        Icon(Icons.access_time, size: 14, color: colors.textTertiary),
        const SizedBox(width: 4),
        // 已发送
        Icon(Icons.check, size: 14, color: colors.textSecondary),
        const SizedBox(width: 4),
        // 已送达
        Icon(Icons.done_all, size: 14, color: colors.textSecondary),
        const SizedBox(width: 4),
        // 已读
        Icon(Icons.done_all, size: 14, color: Colors.lightBlueAccent),
        const SizedBox(width: 4),
        // 失败
        Icon(Icons.error_outline, size: 14, color: colors.error),
      ],
    );
  }
}
