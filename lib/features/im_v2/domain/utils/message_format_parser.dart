/// IM消息格式解析器
///
/// 功能：
/// - 解析类似Markdown的消息格式文本
/// - 支持@提及、链接、粗体、代码等格式
/// - 处理转义字符
///
/// 存储格式：
/// - @提及：`@[显示名](jid)` → 显示为 `@显示名`
/// - 链接：`[文本](url)` → 显示为可点击文本
/// - 粗体：`**文本**` → 显示为粗体
/// - 代码：`` `代码` `` → 显示为等宽字体
library;

/// 消息格式节点类型
enum MessageFormatType {
  /// 普通文本
  text,

  /// @提及
  mention,

  /// 链接
  link,

  /// 粗体
  bold,

  /// 代码
  code,

  /// 标题（公告消息）
  /// 格式：[标题] 正文内容
  /// 标题需要加粗显示并换行
  title,
}

/// 消息格式节点
class MessageFormatNode {
  final MessageFormatType type;
  final String text;
  final Map<String, String>? metadata;

  const MessageFormatNode({
    required this.type,
    required this.text,
    this.metadata,
  });

  @override
  String toString() =>
      'MessageFormatNode(type: $type, text: $text, metadata: $metadata)';
}

/// @提及信息
class MentionInfo {
  final String mentionedBareJid;
  final String displayName;
  final int startIndex;
  final int endIndex;

  const MentionInfo({
    required this.mentionedBareJid,
    required this.displayName,
    required this.startIndex,
    required this.endIndex,
  });
}

/// 解析后的消息
class ParsedMessage {
  final String rawText;
  final List<MessageFormatNode> nodes;
  final List<MentionInfo> mentions;

  const ParsedMessage({
    required this.rawText,
    required this.nodes,
    required this.mentions,
  });

  /// 获取纯文本（用于搜索、复制等）
  String get plainText => nodes.map((node) => node.text).join();
}

/// 消息格式解析器
///
/// 支持的格式：
/// - @提及：`@[显示名](jid)` → 显示 `@显示名`，可点击跳转
/// - 链接：`[文本](url)` → 可点击打开
/// - 纯URL：`https://example.com` → 自动识别为可点击链接
/// - 粗体：`**文本**`
/// - 代码：`` `代码` ``
/// - 转义：`\@`、`\[`、`\]`、`\*`、`` \` ``、`\\`
class ImMessageFormatParser {
  /// URL 正则表达式
  /// 匹配 http/https 开头的 URL
  static final _urlRegExp = RegExp(
    r'https?://[^\s\u4e00-\u9fa5\[\]()（）【】<>《》""'']+',
    caseSensitive: false,
  );

  /// 无协议域名正则表达式
  /// 匹配 baidu.com、www.google.com、example.com:8080 等格式
  /// 支持常见顶级域名：com, cn, org, net, io, co, me, edu, gov, info, xyz, app, dev 等
  /// 支持端口号：example.com:8080
  static final _domainRegExp = RegExp(
    r'(?<![a-zA-Z0-9@/])(?:www\.)?[a-zA-Z0-9][-a-zA-Z0-9]*(?:\.[a-zA-Z0-9][-a-zA-Z0-9]*)*\.(?:com|cn|org|net|io|co|me|edu|gov|info|xyz|app|dev|ai|cc|tv|uk|jp|kr|hk|tw|sg|us|de|fr|ru|in|br|au|ca|nl|it|es|pl|se|no|fi|dk|at|ch|be|cz|hu|pt|ro|bg|gr|tr|ua|vn|th|my|ph|id|nz|za|ar|mx|cl|pe|co\.uk|com\.cn|com\.hk|com\.tw|co\.jp|co\.kr)(?::\d{1,5})?(?:/[^\s\u4e00-\u9fa5\[\]()（）【】<>《》""'']*)?',
    caseSensitive: false,
  );
  /// 解析格式文本
  static ParsedMessage parse(String text) {
    if (text.isEmpty) {
      return const ParsedMessage(rawText: '', nodes: [], mentions: []);
    }

    final nodes = <MessageFormatNode>[];
    final mentions = <MentionInfo>[];
    int i = 0;
    final buffer = StringBuffer();

    // 优先检查标题格式（仅在文本开头）
    // 格式：[标题] 正文内容
    // 标题会加粗显示并换行
    if (text.startsWith('[')) {
      final titleResult = _parseTitle(text);
      if (titleResult != null) {
        nodes.add(titleResult.node);
        i = titleResult.endIndex;
      }
    }

    while (i < text.length) {
      // 处理转义字符
      if (text[i] == '\\' && i + 1 < text.length) {
        final nextChar = text[i + 1];
        if (['@', '[', ']', '*', '`', '\\'].contains(nextChar)) {
          buffer.write(nextChar);
          i += 2;
          continue;
        }
      }

      // 处理@提及：@[显示名](jid)
      if (text[i] == '@' && i + 1 < text.length && text[i + 1] == '[') {
        if (buffer.isNotEmpty) {
          _addTextWithUrlDetection(nodes, buffer.toString());
          buffer.clear();
        }

        final mentionResult = _parseMention(text, i);
        if (mentionResult != null) {
          nodes.add(mentionResult.node);
          mentions.add(mentionResult.info);
          i = mentionResult.endIndex;
          continue;
        }
      }

      // 处理链接：[文本](url)
      if (text[i] == '[' && (i == 0 || text[i - 1] != '\\')) {
        final linkResult = _parseLink(text, i);
        if (linkResult != null) {
          if (buffer.isNotEmpty) {
            _addTextWithUrlDetection(nodes, buffer.toString());
            buffer.clear();
          }
          nodes.add(linkResult.node);
          i = linkResult.endIndex;
          continue;
        }
      }

      // 处理粗体：**文本**
      if (text[i] == '*' &&
          i + 1 < text.length &&
          text[i + 1] == '*' &&
          (i == 0 || text[i - 1] != '\\')) {
        final boldResult = _parseBold(text, i);
        if (boldResult != null) {
          if (buffer.isNotEmpty) {
            _addTextWithUrlDetection(nodes, buffer.toString());
            buffer.clear();
          }
          nodes.add(boldResult.node);
          i = boldResult.endIndex;
          continue;
        }
      }

      // 处理代码：`代码`
      if (text[i] == '`' && (i == 0 || text[i - 1] != '\\')) {
        final codeResult = _parseCode(text, i);
        if (codeResult != null) {
          if (buffer.isNotEmpty) {
            _addTextWithUrlDetection(nodes, buffer.toString());
            buffer.clear();
          }
          nodes.add(codeResult.node);
          i = codeResult.endIndex;
          continue;
        }
      }

      // 普通字符
      buffer.write(text[i]);
      i++;
    }

    // 保存剩余的文本（自动检测 URL）
    if (buffer.isNotEmpty) {
      _addTextWithUrlDetection(nodes, buffer.toString());
    }

    return ParsedMessage(rawText: text, nodes: nodes, mentions: mentions);
  }

  /// 添加文本节点，同时自动检测并拆分 URL
  static void _addTextWithUrlDetection(
    List<MessageFormatNode> nodes,
    String text,
  ) {
    if (text.isEmpty) return;

    // 合并两种匹配：完整 URL 和无协议域名
    final urlMatches = _urlRegExp.allMatches(text).toList();
    final domainMatches = _domainRegExp.allMatches(text).toList();

    // 合并所有匹配并按位置排序，去除重叠
    final allMatches = <_LinkMatch>[];

    for (final match in urlMatches) {
      allMatches.add(_LinkMatch(
        start: match.start,
        end: match.end,
        text: match.group(0)!,
        needsProtocol: false, // 已有协议
      ));
    }

    for (final match in domainMatches) {
      final matchStart = match.start;
      final matchEnd = match.end;
      final matchText = match.group(0)!;

      // 排除文件扩展名误匹配（如 .jpg 中的 .jp，.png 中的 .pl）
      // 如果匹配结束后紧跟字母，说明是文件扩展名的一部分
      if (matchEnd < text.length) {
        final nextChar = text[matchEnd];
        if (RegExp(r'[a-zA-Z]').hasMatch(nextChar)) {
          continue; // 跳过，不是有效域名
        }
      }

      // 排除常见文件扩展名模式（如 filename.jpg, document.pdf）
      // 检查是否匹配到了文件名而非域名
      if (_isLikelyFileName(matchText)) {
        continue;
      }

      // 检查是否与已有的 URL 匹配重叠
      final isOverlapping = allMatches.any((existing) =>
          (matchStart >= existing.start && matchStart < existing.end) ||
          (matchEnd > existing.start && matchEnd <= existing.end) ||
          (matchStart <= existing.start && matchEnd >= existing.end));

      if (!isOverlapping) {
        allMatches.add(_LinkMatch(
          start: matchStart,
          end: matchEnd,
          text: matchText,
          needsProtocol: true, // 需要添加协议
        ));
      }
    }

    if (allMatches.isEmpty) {
      // 没有 URL，直接添加普通文本
      nodes.add(MessageFormatNode(
        type: MessageFormatType.text,
        text: text,
      ));
      return;
    }

    // 按位置排序
    allMatches.sort((a, b) => a.start.compareTo(b.start));

    // 有 URL，拆分文本
    int lastEnd = 0;
    for (final match in allMatches) {
      // 添加 URL 前的普通文本
      if (match.start > lastEnd) {
        nodes.add(MessageFormatNode(
          type: MessageFormatType.text,
          text: text.substring(lastEnd, match.start),
        ));
      }

      // 添加 URL 作为链接
      // 无协议的域名需要添加 https:// 前缀
      final displayText = match.text;
      final url = match.needsProtocol ? 'https://${match.text}' : match.text;

      nodes.add(MessageFormatNode(
        type: MessageFormatType.link,
        text: displayText,
        metadata: {'url': url},
      ));

      lastEnd = match.end;
    }

    // 添加最后一个 URL 后的普通文本
    if (lastEnd < text.length) {
      nodes.add(MessageFormatNode(
        type: MessageFormatType.text,
        text: text.substring(lastEnd),
      ));
    }
  }

  /// 解析@提及：@[显示名](jid)
  static _MentionParseResult? _parseMention(String text, int startIndex) {
    if (startIndex + 2 >= text.length ||
        text[startIndex] != '@' ||
        text[startIndex + 1] != '[') {
      return null;
    }

    int nameEnd = text.indexOf(']', startIndex + 2);
    if (nameEnd == -1) return null;

    final displayName = text.substring(startIndex + 2, nameEnd);

    if (nameEnd + 1 >= text.length || text[nameEnd + 1] != '(') {
      return null;
    }

    int mentionedBareJidEnd = text.indexOf(')', nameEnd + 2);
    if (mentionedBareJidEnd == -1) return null;

    final mentionedBareJid = text.substring(nameEnd + 2, mentionedBareJidEnd);

    return _MentionParseResult(
      node: MessageFormatNode(
        type: MessageFormatType.mention,
        text: '@$displayName',
        metadata: {'mentionedBareJid': mentionedBareJid, 'displayName': displayName},
      ),
      info: MentionInfo(
        mentionedBareJid: mentionedBareJid,
        displayName: displayName,
        startIndex: startIndex,
        endIndex: mentionedBareJidEnd + 1,
      ),
      endIndex: mentionedBareJidEnd + 1,
    );
  }

  /// 解析链接：[文本](url)
  static _ParseResult? _parseLink(String text, int startIndex) {
    if (startIndex + 1 >= text.length || text[startIndex] != '[') {
      return null;
    }

    int textEnd = text.indexOf(']', startIndex + 1);
    if (textEnd == -1) return null;

    final linkText = text.substring(startIndex + 1, textEnd);

    if (textEnd + 1 >= text.length || text[textEnd + 1] != '(') {
      return null;
    }

    int urlEnd = text.indexOf(')', textEnd + 2);
    if (urlEnd == -1) return null;

    final url = text.substring(textEnd + 2, urlEnd);

    return _ParseResult(
      node: MessageFormatNode(
        type: MessageFormatType.link,
        text: linkText,
        metadata: {'url': url},
      ),
      endIndex: urlEnd + 1,
    );
  }

  /// 解析粗体：**文本**
  static _ParseResult? _parseBold(String text, int startIndex) {
    if (startIndex + 2 >= text.length ||
        text[startIndex] != '*' ||
        text[startIndex + 1] != '*') {
      return null;
    }

    int endIndex = text.indexOf('**', startIndex + 2);
    if (endIndex == -1) return null;

    final boldText = text.substring(startIndex + 2, endIndex);

    return _ParseResult(
      node: MessageFormatNode(type: MessageFormatType.bold, text: boldText),
      endIndex: endIndex + 2,
    );
  }

  /// 解析代码：`代码`
  static _ParseResult? _parseCode(String text, int startIndex) {
    if (startIndex + 1 >= text.length || text[startIndex] != '`') {
      return null;
    }

    int endIndex = text.indexOf('`', startIndex + 1);
    if (endIndex == -1) return null;

    final codeText = text.substring(startIndex + 1, endIndex);

    return _ParseResult(
      node: MessageFormatNode(type: MessageFormatType.code, text: codeText),
      endIndex: endIndex + 1,
    );
  }

  /// 解析标题：[标题] 正文内容
  ///
  /// 仅在文本开头识别
  /// 标题会加粗显示并换行
  static _ParseResult? _parseTitle(String text) {
    if (!text.startsWith('[')) return null;

    int endIndex = text.indexOf(']');
    if (endIndex == -1) return null;

    final titleText = text.substring(1, endIndex);

    // 标题不能为空
    if (titleText.trim().isEmpty) return null;

    return _ParseResult(
      node: MessageFormatNode(type: MessageFormatType.title, text: titleText),
      endIndex: endIndex + 1,
    );
  }

  // ===========================================================================
  // 辅助方法
  // ===========================================================================

  /// 检查文本是否像文件名而非域名
  ///
  /// 排除类似 "document.co" "image.in" 这样可能是文件名的情况
  /// 真正的域名通常包含多个点或有明确的路径
  static bool _isLikelyFileName(String text) {
    // 如果包含路径分隔符或端口号，更可能是域名
    if (text.contains('/') || text.contains(':')) return false;

    // 如果只有一个点，检查是否像文件名
    final parts = text.split('.');
    if (parts.length == 2) {
      final name = parts[0];

      // 文件名常见特征：
      // 1. 以 -数字 或 _数字 结尾（如 image-01, file_123）
      // 2. 以 数字- 或 数字_ 开头（如 01-report, 2024_doc）
      // 3. 包含多个连续数字（如 IMG20240101）
      // 4. 名称过长（超过20字符）
      // 5. 包含大写字母混合（如 BingWallpaper, MyDocument）
      if (name.contains(RegExp(r'[-_]\d+$')) || // 以 -数字 或 _数字 结尾
          name.contains(RegExp(r'^\d+[-_]')) || // 以 数字- 或 数字_ 开头
          name.contains(RegExp(r'\d{4,}')) || // 包含4位以上连续数字
          name.length > 20 || // 名称过长
          (name.contains(RegExp(r'[A-Z]')) &&
              name.contains(RegExp(r'[a-z]')) &&
              name.length > 8)) {
        // 大小写混合且较长
        return true;
      }

      // 检查是否是常见的二级域名后缀（这些不太可能是文件名）
      const commonDomainPrefixes = ['www', 'mail', 'api', 'app', 'blog', 'm'];
      if (commonDomainPrefixes.contains(name.toLowerCase())) {
        return false; // 是域名
      }
    }

    return false;
  }

  // ===========================================================================
  // 格式化方法（用于生成格式文本）
  // ===========================================================================

  /// 格式化@提及
  ///
  /// 返回格式：`@[显示名](bareJid)`
  static String formatMention(String displayName, String mentionedBareJid) {
    return '@[$displayName]($mentionedBareJid)';
  }

  /// 格式化链接
  ///
  /// 返回格式：`[文本](url)`
  static String formatLink(String text, String url) {
    return '[$text]($url)';
  }

  /// 转义特殊字符
  static String escape(String text) {
    return text
        .replaceAll('\\', '\\\\')
        .replaceAll('@', '\\@')
        .replaceAll('[', '\\[')
        .replaceAll(']', '\\]')
        .replaceAll('*', '\\*')
        .replaceAll('`', '\\`');
  }

  /// 获取纯文本（快捷方法）
  static String getPlainText(String text) => parse(text).plainText;

  /// 获取所有@提及（快捷方法）
  static List<MentionInfo> getMentions(String text) => parse(text).mentions;
}

/// 解析结果（内部使用）
class _ParseResult {
  final MessageFormatNode node;
  final int endIndex;

  const _ParseResult({required this.node, required this.endIndex});
}

/// @提及解析结果（内部使用）
class _MentionParseResult {
  final MessageFormatNode node;
  final MentionInfo info;
  final int endIndex;

  const _MentionParseResult({
    required this.node,
    required this.info,
    required this.endIndex,
  });
}

/// 链接匹配结果（内部使用）
class _LinkMatch {
  final int start;
  final int end;
  final String text;
  final bool needsProtocol;

  const _LinkMatch({
    required this.start,
    required this.end,
    required this.text,
    required this.needsProtocol,
  });
}
