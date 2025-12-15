#!/usr/bin/env dart

/// whixp协议验证器 - 连接和认证
///
/// 功能：验证whixp生成的连接相关XML是否符合XMPP规范
/// 规范：RFC 6120 (XMPP Core)
///
/// 验证内容：
/// 1. Stream开始元素格式
/// 2. Stream特性协商
/// 3. SASL认证机制选择
/// 4. Resource binding
/// 5. Stream结束元素格式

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
  Logger.info('🔍 whixp连接协议验证器');
  Logger.info('═══════════════════════════════════════════════════════════');
  Logger.info('');

  // 示例1: 验证正确的stream开始元素
  Logger.info('📋 示例1: 验证正确的stream开始元素');
  Logger.info('─────────────────────────────────────────────────────────────');
  final correctStreamStart = '''
<?xml version="1.0"?>
<stream:stream
  from="test1@114.55.60.47"
  to="114.55.60.47"
  version="1.0"
  xml:lang="en"
  xmlns="jabber:client"
  xmlns:stream="http://etherx.jabber.org/streams">
''';

  final result1 = validateStreamStart(correctStreamStart);
  printValidationResult(result1);

  Logger.info('');
  Logger.info('📋 示例2: 验证错误的stream开始元素（缺少version）');
  Logger.info('─────────────────────────────────────────────────────────────');
  final wrongStreamStart = '''
<?xml version="1.0"?>
<stream:stream
  from="test1@114.55.60.47"
  to="114.55.60.47"
  xmlns="jabber:client"
  xmlns:stream="http://etherx.jabber.org/streams">
''';

  final result2 = validateStreamStart(wrongStreamStart);
  printValidationResult(result2);

  Logger.info('');
  Logger.info('📋 示例3: 验证正确的SASL认证请求');
  Logger.info('─────────────────────────────────────────────────────────────');
  final correctSaslAuth = '''
<auth xmlns="urn:ietf:params:xml:ns:xmpp-sasl" mechanism="PLAIN">
  dGVzdDFAMTE0LjU1LjYwLjQ3AHRlc3QxAHRlc3QxcGFzc3dvcmQ=
</auth>
''';

  final result3 = validateSaslAuth(correctSaslAuth);
  printValidationResult(result3);

  Logger.info('');
  Logger.info('📋 示例4: 验证错误的SASL认证（缺少mechanism）');
  Logger.info('─────────────────────────────────────────────────────────────');
  final wrongSaslAuth = '''
<auth xmlns="urn:ietf:params:xml:ns:xmpp-sasl">
  dGVzdDFAMTE0LjU1LjYwLjQ3AHRlc3QxAHRlc3QxcGFzc3dvcmQ=
</auth>
''';

  final result4 = validateSaslAuth(wrongSaslAuth);
  printValidationResult(result4);

  Logger.info('');
  Logger.info('📋 示例5: 验证正确的Resource Binding');
  Logger.info('─────────────────────────────────────────────────────────────');
  final correctResourceBinding = '''
<iq type="set" id="bind_1">
  <bind xmlns="urn:ietf:params:xml:ns:xmpp-bind">
    <resource>mobile</resource>
  </bind>
</iq>
''';

  final result5 = validateResourceBinding(correctResourceBinding);
  printValidationResult(result5);

  Logger.info('');
  Logger.info('📋 示例6: 验证Stream结束元素');
  Logger.info('─────────────────────────────────────────────────────────────');
  final correctStreamEnd = '</stream:stream>';

  final result6 = validateStreamEnd(correctStreamEnd);
  printValidationResult(result6);

  Logger.info('');
  Logger.info('═══════════════════════════════════════════════════════════');
  Logger.info('💡 下一步：在实际连接中捕获XML并验证');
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

/// 验证Stream开始元素
ValidationResult validateStreamStart(String xml) {
  final issues = <Issue>[];

  // 检查1: 必须包含stream:stream元素
  if (!xml.contains('<stream:stream')) {
    issues.add(Issue(
      severity: Severity.error,
      message: '缺少<stream:stream>元素',
      reference: 'RFC 6120 Section 4.2 - Opening a Stream',
    ));
    return ValidationResult(issues: issues);
  }

  // 检查2: 必须包含version属性
  if (!xml.contains('version=')) {
    issues.add(Issue(
      severity: Severity.error,
      message: '缺少version属性，XMPP 1.0要求必须包含version="1.0"',
      reference: 'RFC 6120 Section 4.7.5 - Version Attribute',
    ));
  }

  // 检查3: version应该是1.0
  if (!xml.contains('version="1.0"')) {
    issues.add(Issue(
      severity: Severity.warning,
      message: 'version属性建议使用"1.0"',
      reference: 'RFC 6120 Section 4.7.5',
    ));
  }

  // 检查4: 必须包含xmlns属性
  if (!xml.contains('xmlns="jabber:client"') && !xml.contains('xmlns="jabber:server"')) {
    issues.add(Issue(
      severity: Severity.error,
      message: '缺少xmlns属性，必须是"jabber:client"或"jabber:server"',
      reference: 'RFC 6120 Section 4.8.2 - Namespace Declarations',
    ));
  }

  // 检查5: 必须包含xmlns:stream属性
  if (!xml.contains('xmlns:stream="http://etherx.jabber.org/streams"')) {
    issues.add(Issue(
      severity: Severity.error,
      message: '缺少xmlns:stream属性，必须是"http://etherx.jabber.org/streams"',
      reference: 'RFC 6120 Section 4.8.2',
    ));
  }

  // 检查6: 应该包含to属性
  if (!xml.contains('to=')) {
    issues.add(Issue(
      severity: Severity.warning,
      message: '建议包含to属性指定目标服务器',
      reference: 'RFC 6120 Section 4.7.2 - To Attribute',
    ));
  }

  // 检查7: 应该包含xml:lang属性
  if (!xml.contains('xml:lang=')) {
    issues.add(Issue(
      severity: Severity.info,
      message: '建议包含xml:lang属性指定语言',
      reference: 'RFC 6120 Section 4.7.4 - Lang Attribute',
    ));
  }

  return ValidationResult(issues: issues);
}

/// 验证SASL认证
ValidationResult validateSaslAuth(String xml) {
  final issues = <Issue>[];

  // 检查1: 必须包含auth元素
  if (!xml.contains('<auth')) {
    issues.add(Issue(
      severity: Severity.error,
      message: '缺少<auth>元素',
      reference: 'RFC 6120 Section 6.4 - SASL Negotiation',
    ));
    return ValidationResult(issues: issues);
  }

  // 检查2: 必须包含xmlns属性
  if (!xml.contains('xmlns="urn:ietf:params:xml:ns:xmpp-sasl"')) {
    issues.add(Issue(
      severity: Severity.error,
      message: '缺少正确的xmlns属性，必须是"urn:ietf:params:xml:ns:xmpp-sasl"',
      reference: 'RFC 6120 Section 6.4.2',
    ));
  }

  // 检查3: 必须包含mechanism属性
  if (!xml.contains('mechanism=')) {
    issues.add(Issue(
      severity: Severity.error,
      message: '缺少mechanism属性，必须指定SASL机制（如PLAIN, SCRAM-SHA-1等）',
      reference: 'RFC 6120 Section 6.4.2',
    ));
  }

  // 检查4: 检查常见的SASL机制
  if (xml.contains('mechanism="PLAIN"')) {
    if (!xml.contains('xmlns="urn:ietf:params:xml:ns:xmpp-sasl"')) {
      issues.add(Issue(
        severity: Severity.warning,
        message: 'PLAIN机制不够安全，建议在TLS连接上使用',
        reference: 'RFC 6120 Section 6.4.3 - SASL PLAIN',
      ));
    }
  }

  return ValidationResult(issues: issues);
}

/// 验证Resource Binding
ValidationResult validateResourceBinding(String xml) {
  final issues = <Issue>[];

  // 检查1: 必须是IQ stanza
  if (!xml.contains('<iq')) {
    issues.add(Issue(
      severity: Severity.error,
      message: 'Resource binding必须使用IQ stanza',
      reference: 'RFC 6120 Section 7 - Resource Binding',
    ));
    return ValidationResult(issues: issues);
  }

  // 检查2: IQ type必须是set
  if (!xml.contains('type="set"')) {
    issues.add(Issue(
      severity: Severity.error,
      message: 'Resource binding的IQ type必须是"set"',
      reference: 'RFC 6120 Section 7.3',
    ));
  }

  // 检查3: 必须包含bind元素
  if (!xml.contains('<bind')) {
    issues.add(Issue(
      severity: Severity.error,
      message: '缺少<bind>元素',
      reference: 'RFC 6120 Section 7.3',
    ));
  }

  // 检查4: bind元素必须有正确的namespace
  if (!xml.contains('xmlns="urn:ietf:params:xml:ns:xmpp-bind"')) {
    issues.add(Issue(
      severity: Severity.error,
      message: '<bind>元素缺少正确的xmlns属性',
      reference: 'RFC 6120 Section 7.3',
    ));
  }

  // 检查5: 应该包含resource元素
  if (!xml.contains('<resource>')) {
    issues.add(Issue(
      severity: Severity.info,
      message: '建议包含<resource>元素指定资源名称',
      reference: 'RFC 6120 Section 7.6',
    ));
  }

  // 检查6: 必须包含id属性
  if (!xml.contains('id=')) {
    issues.add(Issue(
      severity: Severity.error,
      message: 'IQ stanza必须包含id属性',
      reference: 'RFC 6120 Section 8.1.3',
    ));
  }

  return ValidationResult(issues: issues);
}

/// 验证Stream结束元素
ValidationResult validateStreamEnd(String xml) {
  final issues = <Issue>[];

  // 检查1: 必须是</stream:stream>
  if (!xml.contains('</stream:stream>')) {
    issues.add(Issue(
      severity: Severity.error,
      message: 'Stream结束元素格式错误，必须是</stream:stream>',
      reference: 'RFC 6120 Section 4.4 - Closing a Stream',
    ));
  }

  // 检查2: 不应该有其他内容
  final trimmed = xml.trim();
  if (trimmed != '</stream:stream>') {
    issues.add(Issue(
      severity: Severity.warning,
      message: 'Stream结束元素后不应该有其他内容',
      reference: 'RFC 6120 Section 4.4',
    ));
  }

  return ValidationResult(issues: issues);
}

/// 打印验证结果
void printValidationResult(ValidationResult result) {
  if (result.isValid) {
    Logger.info('${Colors.green}✅ 验证通过：XML符合RFC 6120规范${Colors.reset}');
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
