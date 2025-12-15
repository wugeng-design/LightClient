#!/usr/bin/env dart

/// whixp协议验证器 - Service Discovery
///
/// 功能：验证whixp生成的Service Discovery相关XML是否符合XMPP规范
/// 规范：XEP-0030 (Service Discovery)
///
/// 验证内容：
/// 1. disco#info请求和响应格式
/// 2. disco#items请求和响应格式
/// 3. Identity元素格式
/// 4. Feature元素格式
/// 5. Item元素格式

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
  Logger.info('🔍 whixp Service Discovery协议验证器');
  Logger.info('═══════════════════════════════════════════════════════════');
  Logger.info('');

  // 示例1: 验证正确的disco#info请求
  Logger.info('📋 示例1: 验证正确的disco#info请求');
  Logger.info('─────────────────────────────────────────────────────────────');
  final correctDiscoInfoRequest = '''
<iq type="get" to="example.com" id="disco_1">
  <query xmlns="http://jabber.org/protocol/disco#info"/>
</iq>
''';

  final result1 = validateDiscoIQ(correctDiscoInfoRequest);
  printValidationResult(result1);

  Logger.info('');
  Logger.info('📋 示例2: 验证正确的disco#info响应');
  Logger.info('─────────────────────────────────────────────────────────────');
  final correctDiscoInfoResponse = '''
<iq type="result" from="example.com" to="user@example.com/resource" id="disco_1">
  <query xmlns="http://jabber.org/protocol/disco#info">
    <identity category="server" type="im" name="Example Server"/>
    <feature var="http://jabber.org/protocol/disco#info"/>
    <feature var="http://jabber.org/protocol/disco#items"/>
    <feature var="urn:xmpp:mam:2"/>
  </query>
</iq>
''';

  final result2 = validateDiscoIQ(correctDiscoInfoResponse);
  printValidationResult(result2);

  Logger.info('');
  Logger.info('📋 示例3: 验证正确的disco#items请求');
  Logger.info('─────────────────────────────────────────────────────────────');
  final correctDiscoItemsRequest = '''
<iq type="get" to="example.com" id="disco_2">
  <query xmlns="http://jabber.org/protocol/disco#items"/>
</iq>
''';

  final result3 = validateDiscoIQ(correctDiscoItemsRequest);
  printValidationResult(result3);

  Logger.info('');
  Logger.info('📋 示例4: 验证正确的disco#items响应');
  Logger.info('─────────────────────────────────────────────────────────────');
  final correctDiscoItemsResponse = '''
<iq type="result" from="example.com" to="user@example.com/resource" id="disco_2">
  <query xmlns="http://jabber.org/protocol/disco#items">
    <item jid="conference.example.com" name="Conference Service"/>
    <item jid="pubsub.example.com" name="Publish-Subscribe Service"/>
  </query>
</iq>
''';

  final result4 = validateDiscoIQ(correctDiscoItemsResponse);
  printValidationResult(result4);

  Logger.info('');
  Logger.info('📋 示例5: 验证错误的请求（缺少xmlns）');
  Logger.info('─────────────────────────────────────────────────────────────');
  final missingNamespace = '''
<iq type="get" to="example.com" id="disco_3">
  <query/>
</iq>
''';

  final result5 = validateDiscoIQ(missingNamespace);
  printValidationResult(result5);

  Logger.info('');
  Logger.info('📋 示例6: 验证错误的identity（缺少必需属性）');
  Logger.info('─────────────────────────────────────────────────────────────');
  final invalidIdentity = '''
<iq type="result" from="example.com" id="disco_4">
  <query xmlns="http://jabber.org/protocol/disco#info">
    <identity name="Server"/>
  </query>
</iq>
''';

  final result6 = validateDiscoIQ(invalidIdentity);
  printValidationResult(result6);

  Logger.info('');
  Logger.info('═══════════════════════════════════════════════════════════');
  Logger.info('💡 下一步：在实际Discovery查询中捕获XML并验证');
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

/// 验证Service Discovery IQ stanza
ValidationResult validateDiscoIQ(String xml) {
  final issues = <Issue>[];

  // 检查1: 必须是IQ stanza
  if (!xml.contains('<iq')) {
    issues.add(Issue(
      severity: Severity.error,
      message: 'Service Discovery必须使用IQ stanza',
      reference: 'XEP-0030 Section 3 - Protocol',
    ));
    return ValidationResult(issues: issues);
  }

  // 检查2: 必须包含type属性
  if (!xml.contains('type=')) {
    issues.add(Issue(
      severity: Severity.error,
      message: 'IQ stanza必须包含type属性',
      reference: 'RFC 6120 Section 8.2.3',
    ));
  }

  // 检查3: type必须是get, result或error
  final validTypes = ['get', 'result', 'error'];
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
      message: 'Service Discovery的IQ type必须是"get", "result"或"error"',
      reference: 'XEP-0030 Section 3',
    ));
  }

  // 检查4: 必须包含id属性
  if (!xml.contains('id=')) {
    issues.add(Issue(
      severity: Severity.error,
      message: 'IQ stanza必须包含id属性',
      reference: 'RFC 6120 Section 8.1.3',
    ));
  }

  // 检查5: 必须包含query元素
  if (!xml.contains('<query')) {
    issues.add(Issue(
      severity: Severity.error,
      message: 'Service Discovery必须包含<query>元素',
      reference: 'XEP-0030 Section 3.1',
    ));
    return ValidationResult(issues: issues);
  }

  // 检查6: query元素必须有正确的namespace
  final isDiscoInfo = xml.contains('xmlns="http://jabber.org/protocol/disco#info"');
  final isDiscoItems = xml.contains('xmlns="http://jabber.org/protocol/disco#items"');

  if (!isDiscoInfo && !isDiscoItems) {
    issues.add(Issue(
      severity: Severity.error,
      message: 'query元素缺少正确的xmlns属性，必须是disco#info或disco#items',
      reference: 'XEP-0030 Section 3.1',
    ));
  }

  // 检查7: 如果是disco#info响应，验证identity和feature
  if (isDiscoInfo && xml.contains('type="result"')) {
    // 检查identity元素
    if (xml.contains('<identity')) {
      final identityMatches = RegExp(r'<identity[^>]*>').allMatches(xml);
      for (final match in identityMatches) {
        final endPos = match.end + 100;
        final identityStr = xml.substring(match.start, endPos > xml.length ? xml.length : endPos).split('>')[0] + '>';

        // 必须有category属性
        if (!identityStr.contains('category=')) {
          issues.add(Issue(
            severity: Severity.error,
            message: '<identity>元素必须包含category属性',
            reference: 'XEP-0030 Section 3.2',
          ));
        }

        // 必须有type属性
        if (!identityStr.contains('type=')) {
          issues.add(Issue(
            severity: Severity.error,
            message: '<identity>元素必须包含type属性',
            reference: 'XEP-0030 Section 3.2',
          ));
        }

        // name属性是可选的
        if (identityStr.contains('name=')) {
          issues.add(Issue(
            severity: Severity.info,
            message: 'identity包含可选的name属性',
            reference: 'XEP-0030 Section 3.2',
          ));
        }

        // 验证常见的category值
        if (identityStr.contains('category=')) {
          final categoryMatch = RegExp(r'category="([^"]+)"').firstMatch(identityStr);
          if (categoryMatch != null) {
            final category = categoryMatch.group(1)!;
            final commonCategories = [
              'account', 'auth', 'automation', 'client', 'collaboration',
              'component', 'conference', 'directory', 'gateway', 'headline',
              'hierarchy', 'proxy', 'pubsub', 'server', 'store'
            ];

            if (!commonCategories.contains(category)) {
              issues.add(Issue(
                severity: Severity.info,
                message: 'category值"$category"不在常见类别中，可能需要在XMPP注册表注册',
                reference: 'XEP-0030 Section 3.2',
              ));
            }
          }
        }
      }
    }

    // 检查feature元素
    if (xml.contains('<feature')) {
      final featureMatches = RegExp(r'<feature[^>]*>').allMatches(xml);
      for (final match in featureMatches) {
        final endPos = match.end + 100;
        final featureStr = xml.substring(match.start, endPos > xml.length ? xml.length : endPos).split('>')[0] + '>';

        // 必须有var属性
        if (!featureStr.contains('var=')) {
          issues.add(Issue(
            severity: Severity.error,
            message: '<feature>元素必须包含var属性',
            reference: 'XEP-0030 Section 3.3',
          ));
        }
      }

      issues.add(Issue(
        severity: Severity.info,
        message: '发现${featureMatches.length}个feature元素',
        reference: 'XEP-0030 Section 3.3',
      ));
    }
  }

  // 检查8: 如果是disco#items响应，验证item元素
  if (isDiscoItems && xml.contains('type="result"')) {
    if (xml.contains('<item')) {
      final itemMatches = RegExp(r'<item[^>]*>').allMatches(xml);
      for (final match in itemMatches) {
        final endPos = match.end + 100;
        final itemStr = xml.substring(match.start, endPos > xml.length ? xml.length : endPos).split('>')[0] + '>';

        // 必须有jid属性
        if (!itemStr.contains('jid=')) {
          issues.add(Issue(
            severity: Severity.error,
            message: '<item>元素必须包含jid属性',
            reference: 'XEP-0030 Section 3.4',
          ));
        }

        // node和name属性是可选的
        if (itemStr.contains('node=')) {
          issues.add(Issue(
            severity: Severity.info,
            message: 'item包含可选的node属性',
            reference: 'XEP-0030 Section 3.4',
          ));
        }

        if (itemStr.contains('name=')) {
          issues.add(Issue(
            severity: Severity.info,
            message: 'item包含可选的name属性',
            reference: 'XEP-0030 Section 3.4',
          ));
        }

        // 验证JID格式
        if (itemStr.contains('jid=')) {
          final jidMatch = RegExp(r'jid="([^"]+)"').firstMatch(itemStr);
          if (jidMatch != null) {
            final jid = jidMatch.group(1)!;
            if (!jid.contains('@') && !jid.contains('.')) {
              issues.add(Issue(
                severity: Severity.warning,
                message: 'JID格式可能不正确（应包含@或.）: $jid',
                reference: 'RFC 6122 - XMPP Address Format',
              ));
            }
          }
        }
      }

      issues.add(Issue(
        severity: Severity.info,
        message: '发现${itemMatches.length}个item元素',
        reference: 'XEP-0030 Section 3.4',
      ));
    }
  }

  // 检查9: 如果是请求，query应该是空的或只有node属性
  if (xml.contains('type="get"')) {
    if (xml.contains('<identity') || xml.contains('<feature') || xml.contains('<item')) {
      issues.add(Issue(
        severity: Severity.warning,
        message: 'type="get"的请求不应包含identity/feature/item元素',
        reference: 'XEP-0030 Section 3.1',
      ));
    }

    // 检查node属性（用于查询特定节点）
    if (xml.contains('<query') && xml.contains('node=')) {
      issues.add(Issue(
        severity: Severity.info,
        message: '请求查询特定节点',
        reference: 'XEP-0030 Section 4',
      ));
    }
  }

  // 检查10: to属性验证
  if (xml.contains('type="get"')) {
    if (!xml.contains('to=')) {
      issues.add(Issue(
        severity: Severity.warning,
        message: 'Discovery请求建议包含to属性指定目标',
        reference: 'XEP-0030 Section 3',
      ));
    }
  }

  return ValidationResult(issues: issues);
}

/// 打印验证结果
void printValidationResult(ValidationResult result) {
  if (result.isValid) {
    Logger.info('${Colors.green}✅ 验证通过：XML符合XEP-0030规范${Colors.reset}');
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
