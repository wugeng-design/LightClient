/// 消息富文本渲染器
///
/// 功能：
/// - 将格式化消息文本渲染为富文本 Widget
/// - 支持 @提及高亮和点击跳转
/// - 支持链接高亮和点击打开
/// - 支持粗体、代码块等格式
library;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../shared/widgets/overlay/overlay.dart';
import '../../domain/utils/message_format_parser.dart';
import '../theme/im_design_tokens.dart';

/// 消息文本渲染器
///
/// 使用示例：
/// ```dart
/// MessageTextRenderer.build(
///   text: '你好 @[张三](user1@server) 请看 [链接](https://example.com)',
///   context: context,
///   isSentByMe: true,
///   onMentionTap: (bareJid, name) => navigateToContact(bareJid),
/// )
/// ```
class MessageTextRenderer {
  /// 渲染格式化的消息文本
  ///
  /// [text] 格式化的消息文本
  /// [context] BuildContext
  /// [isSentByMe] 是否是自己发送的消息（影响颜色）
  /// [baseTextStyle] 基础文字样式
  /// [onMentionTap] @提及点击回调
  /// [maxLines] 最大行数（用于折叠显示）
  /// [overflow] 溢出处理方式
  static Widget build({
    required String text,
    required BuildContext context,
    bool isSentByMe = false,
    TextStyle? baseTextStyle,
    void Function(String mentionedBareJid, String displayName)? onMentionTap,
    int? maxLines,
    TextOverflow? overflow,
  }) {
    if (text.isEmpty) {
      return const Text('');
    }

    // 打印服务器原始消息内容（用于调试）
    if (text.startsWith('[')) {
      print('🔍 [MessageTextRenderer] 原始消息: $text');
      print('🔍 [MessageTextRenderer] 消息长度: ${text.length} 字符');
      print('🔍 [MessageTextRenderer] 消息字节: ${text.codeUnits.length} bytes');
    }

    final parsed = ImMessageFormatParser.parse(text);

    // 如果没有格式节点，直接返回普通文本
    if (parsed.nodes.isEmpty) {
      return Text(
        text,
        style: baseTextStyle,
        maxLines: maxLines,
        overflow: overflow,
      );
    }

    final colors = ImDesignTokens.colorSchemeOf(context);
    final textSpans = <TextSpan>[];

    for (final node in parsed.nodes) {
      switch (node.type) {
        case MessageFormatType.title:
          // 标题：加粗并添加换行，两边加【】符号
          textSpans.add(TextSpan(
            text: '【${node.text}】',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ));
          // 添加换行
          textSpans.add(const TextSpan(text: '\n'));

        case MessageFormatType.text:
          textSpans.add(TextSpan(text: node.text));

        case MessageFormatType.mention:
          final mentionedBareJid = node.metadata!['mentionedBareJid']!;
          final displayName = node.metadata!['displayName']!;

          // @提及颜色：发送的用深蓝，接收的用橙色
          final mentionColor = isSentByMe
              ? const Color(0xFF0066CC) // 深蓝色
              : const Color(0xFFFF8C00); // 橙色

          textSpans.add(TextSpan(
            text: node.text,
            style: TextStyle(
              color: mentionColor,
              fontWeight: FontWeight.bold,
            ),
            recognizer: onMentionTap != null
                ? (TapGestureRecognizer()
                  ..onTap = () => onMentionTap(mentionedBareJid, displayName))
                : null,
          ));

        case MessageFormatType.link:
          final url = node.metadata!['url']!;

          // 链接颜色
          final linkColor = isSentByMe
              ? const Color(0xFF0056B3) // 深蓝色
              : const Color(0xFF1E90FF); // 标准蓝色

          textSpans.add(TextSpan(
            text: node.text,
            style: TextStyle(
              color: linkColor,
              decoration: TextDecoration.underline,
              decorationColor: linkColor,
            ),
            recognizer: TapGestureRecognizer()
              ..onTap = () => _openUrl(url, context),
          ));

        case MessageFormatType.bold:
          textSpans.add(TextSpan(
            text: node.text,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ));

        case MessageFormatType.code:
          textSpans.add(TextSpan(
            text: node.text,
            style: TextStyle(
              fontFamily: 'monospace',
              backgroundColor: colors.divider.withValues(alpha: 0.3),
            ),
          ));
      }
    }

    return RichText(
      text: TextSpan(
        children: textSpans,
        style: baseTextStyle ?? DefaultTextStyle.of(context).style,
      ),
      maxLines: maxLines,
      overflow: overflow ?? TextOverflow.clip,
    );
  }

  /// 打开链接
  static Future<void> _openUrl(String url, BuildContext context) async {
    final uri = Uri.tryParse(url);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else {
      if (context.mounted) {
        AppToast.error(context, '无法打开链接: $url');
      }
    }
  }

  /// 获取纯文本（用于复制等）
  static String getPlainText(String text) {
    return ImMessageFormatParser.getPlainText(text);
  }

  /// 获取所有 @提及
  static List<MentionInfo> getMentions(String text) {
    return ImMessageFormatParser.getMentions(text);
  }
}
