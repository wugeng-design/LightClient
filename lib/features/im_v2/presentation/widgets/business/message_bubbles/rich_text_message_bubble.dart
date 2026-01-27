/// 富文本消息气泡
///
/// 功能：
/// - 渲染 @提及（高亮 + 点击跳转）
/// - 渲染链接（高亮 + 点击打开）
/// - 渲染粗体、代码块
/// - 支持回复预览
/// - 支持已编辑标记
/// - 支持长消息折叠（默认显示 2 行，点击展开/收起）
library;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_chat_core/flutter_chat_core.dart' as chat_core;

import '../../../theme/im_design_tokens.dart';
import '../../../theme/message_styles.dart';
import '../../../utils/message_text_renderer.dart';
import '../message_detail_overlay.dart';

/// 触发折叠的行数阈值（超过此行数才折叠）
const int _kFoldThresholdLines = 33;

/// 折叠后显示的行数（标题1行+内容2行）
const int _kCollapsedDisplayLines = 3;

/// 富文本消息气泡
///
/// 用于替代默认的 SimpleTextMessage，支持 @提及、链接等富文本渲染
class RichTextMessageBubble extends StatefulWidget {
  const RichTextMessageBubble({
    super.key,
    required this.message,
    required this.isSentByMe,
    this.onMentionTap,
    this.onRetry,
    this.foldThreshold = _kFoldThresholdLines,
    this.collapsedLines = _kCollapsedDisplayLines,
  });

  /// 消息数据
  final chat_core.TextMessage message;

  /// 是否是自己发送的
  final bool isSentByMe;

  /// @提及点击回调
  final void Function(String mentionedBareJid, String displayName)? onMentionTap;

  /// 重试回调（消息发送失败时）
  final VoidCallback? onRetry;

  /// 触发折叠的行数阈值（超过此行数才折叠）
  final int foldThreshold;

  /// 折叠后显示的行数
  final int collapsedLines;

  @override
  State<RichTextMessageBubble> createState() => _RichTextMessageBubbleState();
}

class _RichTextMessageBubbleState extends State<RichTextMessageBubble> {
  /// 是否需要折叠（文本超过最大行数）
  bool _needsCollapse = false;

  bool get _isEdited => widget.message.metadata?['isEdited'] == true;
  bool get _isOnlyEmoji => widget.message.metadata?['isOnlyEmoji'] == true;

  @override
  Widget build(BuildContext context) {
    final colors = ImDesignTokens.colorSchemeOf(context);

    return GestureDetector(
      onDoubleTap: () {
        // 双击弹出消息详情
        showMessageDetailOverlay(
          context: context,
          text: widget.message.text,
        );
      },
      child: Container(
      constraints: MessageStyles.bubbleConstraints,
      padding: _isOnlyEmoji
          ? MessageStyles.bubblePaddingEmoji
          : MessageStyles.bubblePadding,
      decoration: _isOnlyEmoji
          ? null
          : MessageStyles.bubble(
              widget.isSentByMe
                  ? colors.messageBubbleSent
                  : colors.messageBubbleReceived,
              radius: widget.isSentByMe
                  ? MessageStyles.bubbleRadiusSent
                  : MessageStyles.bubbleRadiusReceived,
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // 消息内容
          _buildContent(context, colors),
          const SizedBox(height: 4),
          // 时间和状态
          _buildTimeAndStatus(context, colors),
        ],
      ),
      ),
    );
  }

  Widget _buildContent(BuildContext context, ImColorScheme colors) {
    // 纯 Emoji 消息使用大字体，不折叠
    if (_isOnlyEmoji) {
      return Text(
        widget.message.text,
        style: MessageStyles.emojiText,
      );
    }

    // 富文本消息
    final textColor = widget.isSentByMe ? colors.textPrimary : colors.textPrimary;
    final baseStyle = MessageStyles.bodyText(textColor);

    // 使用 LayoutBuilder 检测是否需要折叠
    return LayoutBuilder(
      builder: (context, constraints) {
        // 创建 TextPainter 计算文本行数
        final textSpan = TextSpan(
          text: widget.message.text,
          style: baseStyle,
        );
        final textPainter = TextPainter(
          text: textSpan,
          maxLines: widget.foldThreshold + 1, // 多算一行用于判断是否溢出
          textDirection: TextDirection.ltr,
        );
        textPainter.layout(maxWidth: constraints.maxWidth);

        // 判断是否需要折叠（超过阈值行数）
        _needsCollapse = textPainter.didExceedMaxLines;

        if (!_needsCollapse) {
          // 不需要折叠，直接显示完整内容
          return MessageTextRenderer.build(
            text: widget.message.text,
            context: context,
            isSentByMe: widget.isSentByMe,
            baseTextStyle: baseStyle,
            onMentionTap: widget.onMentionTap,
          );
        }

        // 需要折叠：显示截断内容 + "更多"在同一行
        final moreColor = widget.isSentByMe
            ? colors.onPrimary.withValues(alpha: 0.8)
            : colors.primary;

        // 先转换标题格式（添加换行），再截断
        final convertedText = _convertBrackets(widget.message.text);
        final truncatedText = _truncateText(convertedText, widget.collapsedLines, constraints.maxWidth, baseStyle);

        // 分离标题和内容，标题需要加粗
        String? titlePart;
        String contentPart = truncatedText;
        if (truncatedText.startsWith('【')) {
          final closeIndex = truncatedText.indexOf('】');
          if (closeIndex > 0) {
            titlePart = truncatedText.substring(0, closeIndex + 1);
            contentPart = truncatedText.substring(closeIndex + 1);
          }
        }

        // 不使用 maxLines，因为截断算法已经控制了行数
        return Text.rich(
          TextSpan(
            children: [
              // 标题（加粗）
              if (titlePart != null)
                TextSpan(
                  text: titlePart,
                  style: baseStyle.copyWith(fontWeight: FontWeight.bold),
                ),
              // 内容
              TextSpan(
                text: contentPart,
                style: baseStyle,
              ),
              // "...更多"在同一行
              TextSpan(
                text: '...',
                style: baseStyle,
              ),
              TextSpan(
                text: '更多',
                style: TextStyle(
                  color: moreColor,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
                recognizer: TapGestureRecognizer()
                  ..onTap = () {
                    showMessageDetailOverlay(
                      context: context,
                      text: widget.message.text,
                    );
                  },
              ),
            ],
          ),
        );
      },
    );
  }

  /// 将半角方括号转换为全角方括号，并在标题后换行
  ///
  /// [text] -> 【text】\n内容
  String _convertBrackets(String text) {
    // 检查是否有标题
    if (text.startsWith('[') || text.startsWith('【')) {
      final isHalfWidth = text.startsWith('[');
      final closeChar = isHalfWidth ? ']' : '】';
      final closeIndex = text.indexOf(closeChar);

      if (closeIndex > 0) {
        final title = text.substring(1, closeIndex);
        var rest = text.substring(closeIndex + 1).trimLeft();
        // 返回格式：【标题】\n内容
        return '【$title】\n$rest';
      }
    }
    return text;
  }

  /// 截断文本到指定行数，为"...更多"预留空间
  ///
  /// 保护标题：如果文本以【】开头，标题行不会被截断
  String _truncateText(String text, int maxLines, double maxWidth, TextStyle style) {
    // 找到标题结束位置（保护标题不被截断）
    // 已转换后的文本格式为：【标题】\n内容
    int titleEndIndex = 0;
    if (text.startsWith('【')) {
      final closeIndex = text.indexOf('】');
      if (closeIndex > 0) {
        titleEndIndex = closeIndex + 1;
        // 跳过标题后的换行符
        if (titleEndIndex < text.length && text[titleEndIndex] == '\n') {
          titleEndIndex++;
        }
      }
    }

    // "...更多"需要的宽度
    final moreText = '...更多';
    final morePainter = TextPainter(
      text: TextSpan(text: moreText, style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    final moreWidth = morePainter.width + 20;

    // 计算每行高度
    final lineHeight = style.fontSize! * (style.height ?? 1.2);

    // 最后一行可用宽度
    final lastLineAvailableWidth = maxWidth - moreWidth;

    // 使用二分查找找到合适的截断位置
    // 搜索范围从标题结束位置开始
    var left = titleEndIndex;
    var right = text.length;
    var bestOffset = titleEndIndex;

    while (left < right) {
      final mid = (left + right + 1) ~/ 2;
      final testText = text.substring(0, mid);

      final testPainter = TextPainter(
        text: TextSpan(text: testText, style: style),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: maxWidth);

      // 检查是否在允许的行数内，且最后一行有足够空间
      final textHeight = testPainter.height;
      final numLines = (textHeight / lineHeight).ceil();

      if (numLines < maxLines) {
        // 还没到最后一行，可以继续加
        left = mid;
        bestOffset = mid;
      } else if (numLines == maxLines) {
        // 到了最后一行，检查是否有足够空间给"...更多"
        final lastLineWidth = testPainter.width;
        // 获取最后一行的实际宽度
        final boxes = testPainter.getBoxesForSelection(
          TextSelection(baseOffset: 0, extentOffset: mid),
        );
        final lastBox = boxes.isNotEmpty ? boxes.last : null;
        final actualLastLineWidth = lastBox?.right ?? lastLineWidth;

        if (actualLastLineWidth <= lastLineAvailableWidth) {
          left = mid;
          bestOffset = mid;
        } else {
          right = mid - 1;
        }
      } else {
        // 超过了最大行数
        right = mid - 1;
      }
    }

    // 截断文本
    var truncatedText = text.substring(0, bestOffset);

    // 移除末尾的空白和标点
    truncatedText = truncatedText.trimRight();
    while (truncatedText.isNotEmpty &&
           (truncatedText.endsWith(',') ||
            truncatedText.endsWith('，') ||
            truncatedText.endsWith('。') ||
            truncatedText.endsWith('.') ||
            truncatedText.endsWith(' '))) {
      truncatedText = truncatedText.substring(0, truncatedText.length - 1);
    }

    return truncatedText;
  }

  /// 构建状态行（微信风格：不显示时间，只显示状态图标）
  Widget _buildTimeAndStatus(BuildContext context, ImColorScheme colors) {
    // 微信风格：不在气泡中显示时间，时间通过分隔线集中显示
    // 已编辑文字统一使用深色
    final secondaryColor = colors.textSecondary;

    // 如果没有需要显示的内容（接收方消息且未编辑），返回空
    if (!widget.isSentByMe && !_isEdited) {
      return const SizedBox.shrink();
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        // 已编辑标记
        if (_isEdited) ...[
          Text(
            '已编辑',
            style: MessageStyles.editedText(secondaryColor),
          ),
          if (widget.isSentByMe) const SizedBox(width: 4),
        ],
        // 状态图标（仅发送方显示）- 已禁用
        // if (widget.isSentByMe) _buildStatusIcon(colors),
      ],
    );
  }

}
