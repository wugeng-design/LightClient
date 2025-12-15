import 'package:flutter/material.dart';
import 'package:flutter_html/flutter_html.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:url_launcher/url_launcher.dart';

/// HTML 富文本显示组件
///
/// 功能:
/// - 渲染 HTML 内容
/// - 支持图片加载
/// - 支持链接点击
/// - 自适应主题样式
class HtmlContentWidget extends StatelessWidget {
  const HtmlContentWidget({
    super.key,
    required this.content,
    this.onLinkTap,
    this.onImageTap,
    this.textStyle,
    this.linkStyle,
  });

  /// HTML 内容
  final String content;

  /// 链接点击回调
  final void Function(String? url)? onLinkTap;

  /// 图片点击回调
  final void Function(String? url, BuildContext context)? onImageTap;

  /// 文本样式
  final TextStyle? textStyle;

  /// 链接样式
  final TextStyle? linkStyle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Html(
      data: content,
      style: {
        'body': Style(
          margin: Margins.zero,
          padding: HtmlPaddings.zero,
          fontSize: FontSize(16),
          lineHeight: const LineHeight(1.6),
          color: theme.textTheme.bodyLarge?.color,
        ),
        'p': Style(
          margin: Margins.only(bottom: 12),
        ),
        'a': Style(
          color: theme.colorScheme.primary,
          textDecoration: TextDecoration.underline,
        ),
        'img': Style(
          margin: Margins.symmetric(vertical: 8),
        ),
        'h1': Style(
          fontSize: FontSize(24),
          fontWeight: FontWeight.bold,
          margin: Margins.only(bottom: 16, top: 16),
        ),
        'h2': Style(
          fontSize: FontSize(20),
          fontWeight: FontWeight.bold,
          margin: Margins.only(bottom: 14, top: 14),
        ),
        'h3': Style(
          fontSize: FontSize(18),
          fontWeight: FontWeight.bold,
          margin: Margins.only(bottom: 12, top: 12),
        ),
        'ul': Style(
          margin: Margins.only(bottom: 12),
        ),
        'ol': Style(
          margin: Margins.only(bottom: 12),
        ),
        'li': Style(
          margin: Margins.only(bottom: 6),
        ),
        'blockquote': Style(
          margin: Margins.only(left: 16, bottom: 12),
          padding: HtmlPaddings.only(left: 12),
          border: Border(
            left: BorderSide(
              color: theme.colorScheme.primary.withValues(alpha: 0.3),
              width: 3,
            ),
          ),
          backgroundColor: theme.colorScheme.surfaceContainerHighest,
        ),
        'code': Style(
          backgroundColor: theme.colorScheme.surfaceContainerHighest,
          padding: HtmlPaddings.symmetric(horizontal: 4, vertical: 2),
          fontFamily: 'monospace',
        ),
        'pre': Style(
          backgroundColor: theme.colorScheme.surfaceContainerHighest,
          padding: HtmlPaddings.all(12),
          margin: Margins.only(bottom: 12),
        ),
        'table': Style(
          margin: Margins.only(bottom: 12),
          border: Border.all(color: theme.dividerColor),
        ),
        'th': Style(
          padding: HtmlPaddings.all(8),
          backgroundColor: theme.colorScheme.surfaceContainerHighest,
          border: Border.all(color: theme.dividerColor),
        ),
        'td': Style(
          padding: HtmlPaddings.all(8),
          border: Border.all(color: theme.dividerColor),
        ),
      },
      onLinkTap: (url, _, __) {
        if (onLinkTap != null) {
          onLinkTap!(url);
        } else {
          _handleLinkTap(url);
        }
      },
      // Image tap handling is implemented via TagExtension below (flutter_html 3.0.0 removed onImageTap parameter)
      extensions: [
        // 自定义图片加载
        TagExtension(
          tagsToExtend: {'img'},
          builder: (extensionContext) {
            final src = extensionContext.attributes['src'];
            if (src == null || src.isEmpty) {
              return const SizedBox.shrink();
            }

            return GestureDetector(
              onTap: () {
                if (onImageTap != null) {
                  onImageTap!(src, context);
                }
              },
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: CachedNetworkImage(
                  imageUrl: src,
                  fit: BoxFit.cover,
                  placeholder: (context, url) => Container(
                    height: 200,
                    color: theme.colorScheme.surfaceContainerHighest,
                    child: Center(
                      child: CircularProgressIndicator(
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ),
                  errorWidget: (context, url, error) => Container(
                    height: 200,
                    color: theme.colorScheme.surfaceContainerHighest,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.broken_image_outlined,
                          size: 48,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '图片加载失败',
                          style: TextStyle(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  /// 默认链接处理
  Future<void> _handleLinkTap(String? url) async {
    if (url == null || url.isEmpty) return;

    final uri = Uri.tryParse(url);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }
}
