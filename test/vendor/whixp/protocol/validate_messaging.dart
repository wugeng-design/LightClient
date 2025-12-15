#!/usr/bin/env dart

/// whixp协议验证器 - 消息格式
///
/// 功能：验证whixp生成的消息相关XML是否符合XMPP规范
/// 规范：RFC 6121 (XMPP IM)
///
/// 验证内容：
/// 1. Message stanza基本结构
/// 2. Message type属性
/// 3. 消息体编码
/// 4. 特殊字符和XML实体
/// 5. 消息ID格式

import 'package:arise_edx/core/logging/logger.dart';

// 颜色输出
class Colors {
  static const String reset = '\x1B[0m';
  static const String green = '\x1B[32m';
  static const String red = '\x1B[31m';
  static const String cyan = '\x1B[36m';
  static const String yellow = '\x1B[33m';
  static const String bold = '\x1B[1m';
}

void main() {
  Logger.info('═══════════════════════════════════════════════════════════');
  Logger.info('🔍 whixp消息协议验证器');
  Logger.info('═══════════════════════════════════════════════════════════');
  Logger.info('');

  // 示例1: 验证正确的chat消息
  Logger.info('📋 示例1: 验证正确的chat消息');
  Logger.info('─────────────────────────────────────────────────────────────');
  final correctChatMessage = '''
<message from="test1@114.55.60.47/mobile" to="test2@114.55.60.47" type="chat" id="msg_123">
  <body>Hello, how are you?</body>
</message>
''';

  final result1 = validateMessage(correctChatMessage);
  printValidationResult(result1);

  Logger.info('');
  Logger.info('📋 示例2: 验证错误的消息（缺少type）');
  Logger.info('─────────────────────────────────────────────────────────────');
  final missingTypeMessage = '''
<message from="test1@114.55.60.47" to="test2@114.55.60.47" id="msg_123">
  <body>Hello</body>
</message>
''';

  final result2 = validateMessage(missingTypeMessage);
  printValidationResult(result2);

  Logger.info('');
  Logger.info('📋 示例3: 验证包含emoji的消息');
  Logger.info('─────────────────────────────────────────────────────────────');
  final emojiMessage = '''
<message from="test1@114.55.60.47" to="test2@114.55.60.47" type="chat" id="msg_emoji">
  <body>😀 Hello! 🎉</body>
</message>
''';

  final result3 = validateMessage(emojiMessage);
  printValidationResult(result3);

  Logger.info('');
  Logger.info('📋 示例4: 验证XML实体编码');
  Logger.info('─────────────────────────────────────────────────────────────');
  final xmlEntitiesMessage = '''
<message from="test1@114.55.60.47" to="test2@114.55.60.47" type="chat" id="msg_entities">
  <body>&lt;tag&gt; &amp; &quot;quotes&quot; &apos;apostrophe&apos;</body>
</message>
''';

  final result4 = validateMessage(xmlEntitiesMessage);
  printValidationResult(result4);

  Logger.info('');
  Logger.info('📋 示例5: 验证groupchat消息');
  Logger.info('─────────────────────────────────────────────────────────────');
  final groupchatMessage = '''
<message from="room@conference.server.com/user1" to="test2@114.55.60.47" type="groupchat" id="msg_gc">
  <body>Group message</body>
</message>
''';

  final result5 = validateMessage(groupchatMessage);
  printValidationResult(result5);

  Logger.info('');
  Logger.info('📋 示例6: 验证错误的消息（未转义的特殊字符）');
  Logger.info('─────────────────────────────────────────────────────────────');
  final unescapedMessage = '''
<message from="test1@114.55.60.47" to="test2@114.55.60.47" type="chat" id="msg_bad">
  <body>Test < > & message</body>
</message>
''';

  final result6 = validateMessage(unescapedMessage);
  printValidationResult(result6);

  Logger.info('');
  Logger.info('═══════════════════════════════════════════════════════════');
  Logger.info('💡 下一步：在实际消息收发中捕获XML并验证');
  Logger.info('═══════════════════════════════════════════════════════════');
}

/// 验证结果
class ValidationResult {
  final List<Issue> issues;

  ValidationResult({required this.issues});

  bool get isValid => issues.where((i) => i.severity == Severity.error).isEmpty;
  int get errorCount => issues.where((i) => i.severity == Severity.error).length;
  int get warningCount => issues.where((i) => i.severity == Severity.warning).length;
}

/// 问题
class Issue {
  final Severity severity;
  final String message;
  final String reference;

  Issue({
    required this.severity,
    required this.message,
    required this.reference,
  });
}

/// 严重程度
enum Severity {
  error,
  warning,
  info,
}

/// 验证Message stanza
ValidationResult validateMessage(String xml) {
  final issues = <Issue>[];

  // 检查1: 必须包含message元素
  if (!xml.contains('<message')) {
    issues.add(Issue(
      severity: Severity.error,
      message: '缺少<message>元素',
      reference: 'RFC 6121 Section 5.1 - Message Syntax',
    ));
    return ValidationResult(issues: issues);
  }

  // 检查2: 必须包含to属性（某些情况可选，但大多数情况必需）
  if (!xml.contains('to=')) {
    issues.add(Issue(
      severity: Severity.warning,
      message: '缺少to属性，建议指定消息接收方',
      reference: 'RFC 6121 Section 5.1',
    ));
  }

  // 检查3: 应该包含from属性
  if (!xml.contains('from=')) {
    issues.add(Issue(
      severity: Severity.info,
      message: '缺少from属性（服务器通常会自动添加）',
      reference: 'RFC 6121 Section 5.1',
    ));
  }

  // 检查4: 应该包含type属性
  if (!xml.contains('type=')) {
    issues.add(Issue(
      severity: Severity.warning,
      message: '缺少type属性，建议指定消息类型（chat, groupchat, headline, error）',
      reference: 'RFC 6121 Section 5.2.2 - Type Attribute',
    ));
  } else {
    // 检查type值是否有效
    final validTypes = ['chat', 'error', 'groupchat', 'headline', 'normal'];
    var hasValidType = false;
    for (final type in validTypes) {
      if (xml.contains('type="$type"')) {
        hasValidType = true;
        break;
      }
    }

    if (!hasValidType) {
      issues.add(Issue(
        severity: Severity.error,
        message: 'type属性值无效，必须是: chat, error, groupchat, headline, 或 normal',
        reference: 'RFC 6121 Section 5.2.2',
      ));
    }
  }

  // 检查5: 应该包含id属性
  if (!xml.contains('id=')) {
    issues.add(Issue(
      severity: Severity.warning,
      message: '缺少id属性，建议为消息生成唯一ID以便追踪',
      reference: 'RFC 6120 Section 8.1.3 - id Attribute',
    ));
  }

  // 检查6: chat和groupchat消息应该包含body元素
  if (xml.contains('type="chat"') || xml.contains('type="groupchat"')) {
    if (!xml.contains('<body>')) {
      issues.add(Issue(
        severity: Severity.warning,
        message: 'chat/groupchat消息建议包含<body>元素',
        reference: 'RFC 6121 Section 5.2.3 - Body Element',
      ));
    }
  }

  // 检查7: 检查body内容是否正确转义
  if (xml.contains('<body>')) {
    final bodyMatch = RegExp(r'<body>(.*?)</body>', dotAll: true).firstMatch(xml);
    if (bodyMatch != null) {
      final bodyContent = bodyMatch.group(1)!;

      // 检查是否有未转义的特殊字符
      if (bodyContent.contains(RegExp(r'<(?![a-zA-Z/])'))) {
        issues.add(Issue(
          severity: Severity.error,
          message: 'body中包含未转义的 < 字符，应使用 &lt;',
          reference: 'XML 1.0 Section 2.4 - Character Data',
        ));
      }

      if (bodyContent.contains(RegExp(r'&(?![a-zA-Z]+;)'))) {
        issues.add(Issue(
          severity: Severity.error,
          message: 'body中包含未转义的 & 字符，应使用 &amp;',
          reference: 'XML 1.0 Section 2.4',
        ));
      }
    }
  }

  // 检查8: JID格式验证（简单检查）
  if (xml.contains('to=')) {
    final toMatch = RegExp(r'to="([^"]+)"').firstMatch(xml);
    if (toMatch != null) {
      final toJid = toMatch.group(1)!;
      if (!toJid.contains('@') && !toJid.contains('.')) {
        issues.add(Issue(
          severity: Severity.warning,
          message: 'to属性的JID格式可能不正确（应包含@或.）',
          reference: 'RFC 6122 - XMPP Address Format',
        ));
      }
    }
  }

  if (xml.contains('from=')) {
    final fromMatch = RegExp(r'from="([^"]+)"').firstMatch(xml);
    if (fromMatch != null) {
      final fromJid = fromMatch.group(1)!;
      if (!fromJid.contains('@') && !fromJid.contains('.')) {
        issues.add(Issue(
          severity: Severity.warning,
          message: 'from属性的JID格式可能不正确（应包含@或.）',
          reference: 'RFC 6122 - XMPP Address Format',
        ));
      }
    }
  }

  // 检查9: 验证XML结构完整
  final openTags = '<message'.allMatches(xml).length;
  final closeTags = '</message>'.allMatches(xml).length;
  if (openTags != closeTags) {
    issues.add(Issue(
      severity: Severity.error,
      message: 'XML结构不完整，<message>标签未正确闭合',
      reference: 'XML 1.0 - Well-Formed Document',
    ));
  }

  return ValidationResult(issues: issues);
}

/// 打印验证结果
void printValidationResult(ValidationResult result) {
  if (result.isValid) {
    Logger.info('${Colors.green}✅ 验证通过：XML符合RFC 6121规范${Colors.reset}');
  } else {
    Logger.info('${Colors.red}❌ 验证失败：发现 ${result.errorCount} 个错误, ${result.warningCount} 个警告${Colors.reset}');
    Logger.info('');

    for (final issue in result.issues) {
      final icon = issue.severity == Severity.error
          ? '❌'
          : issue.severity == Severity.warning
              ? '⚠️'
              : 'ℹ️';

      final color = issue.severity == Severity.error
          ? Colors.red
          : issue.severity == Severity.warning
              ? Colors.yellow
              : Colors.cyan;

      Logger.info('$icon $color${issue.severity.name.toUpperCase()}: ${issue.message}${Colors.reset}');
      Logger.info('   📖 规范: ${issue.reference}');
      Logger.info('');
    }
  }
}
