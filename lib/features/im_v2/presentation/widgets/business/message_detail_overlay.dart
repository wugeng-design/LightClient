/// 消息详情弹窗
///
/// 双击消息后弹出，全屏展示消息完整内容
/// 点击任意位置关闭
import 'package:flutter/material.dart';

/// 显示消息详情弹窗
///
/// [context] - 上下文
/// [text] - 消息文本内容
void showMessageDetailOverlay({
  required BuildContext context,
  required String text,
}) {
  Navigator.of(context).push(
    _MessageDetailRoute(text: text),
  );
}

/// 消息详情路由 - 全屏弹窗
class _MessageDetailRoute extends PopupRoute<void> {
  _MessageDetailRoute({required this.text});

  final String text;

  @override
  Color? get barrierColor => const Color(0xFFF5F5F5);

  @override
  bool get barrierDismissible => true;

  @override
  String? get barrierLabel => '关闭';

  @override
  Duration get transitionDuration => const Duration(milliseconds: 200);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    return _MessageDetailOverlay(
      text: text,
      animation: animation,
    );
  }
}

/// 消息详情全屏弹窗
class _MessageDetailOverlay extends StatelessWidget {
  const _MessageDetailOverlay({
    required this.text,
    required this.animation,
  });

  final String text;
  final Animation<double> animation;

  @override
  Widget build(BuildContext context) {
    final safePadding = MediaQuery.of(context).padding;

    // 格式化文本
    final formattedText = _formatText(text);

    return FadeTransition(
      opacity: animation,
      child: GestureDetector(
        onTap: () => Navigator.pop(context),
        child: Material(
          color: Colors.transparent,
          child: Container(
            width: double.infinity,
            height: double.infinity,
            padding: EdgeInsets.only(
              left: 24,
              right: 24,
              top: safePadding.top + 20,
              bottom: safePadding.bottom + 20,
            ),
            child: Center(
              child: SingleChildScrollView(
                child: Text.rich(
                  _buildTextSpan(formattedText),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// 格式化文本：转换方括号并在标题后换行
  String _formatText(String text) {
    // 检查是否有标题
    if (text.startsWith('[') || text.startsWith('【')) {
      final isHalfWidth = text.startsWith('[');
      final closeChar = isHalfWidth ? ']' : '】';
      final closeIndex = text.indexOf(closeChar);

      if (closeIndex > 0) {
        // 提取标题内容
        final titleContent = text.substring(1, closeIndex);
        var rest = text.substring(closeIndex + 1);

        // 移除标题后的空格
        rest = rest.trimLeft();

        // 返回格式化后的文本：【标题】\n内容
        return '【$titleContent】\n$rest';
      }
    }
    return text;
  }

  /// 构建带样式的 TextSpan（标题加粗）
  TextSpan _buildTextSpan(String formattedText) {
    const baseStyle = TextStyle(
      color: Color(0xFF333333),
      fontSize: 22,
      height: 1.6,
    );

    // 检查是否有标题
    if (formattedText.startsWith('【')) {
      final closeIndex = formattedText.indexOf('】');
      if (closeIndex > 0) {
        final title = formattedText.substring(0, closeIndex + 1);
        final content = formattedText.substring(closeIndex + 1);

        return TextSpan(
          children: [
            TextSpan(
              text: title,
              style: baseStyle.copyWith(fontWeight: FontWeight.bold),
            ),
            TextSpan(
              text: content,
              style: baseStyle,
            ),
          ],
        );
      }
    }

    return TextSpan(text: formattedText, style: baseStyle);
  }
}
