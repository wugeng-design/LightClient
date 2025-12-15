#!/usr/bin/env dart

/// whixp协议验证器 - Roster管理
///
/// 功能：验证whixp生成的Roster相关XML是否符合XMPP规范
/// 规范：RFC 6121 Section 2 (Managing the Roster)
///
/// 验证内容：
/// 1. Roster获取请求格式
/// 2. Roster添加/更新请求格式
/// 3. Roster删除请求格式
/// 4. Roster推送格式
/// 5. 订阅状态验证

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
  Logger.info('🔍 whixp Roster协议验证器');
  Logger.info('═══════════════════════════════════════════════════════════');
  Logger.info('');

  // 示例1: 验证正确的Roster获取请求
  Logger.info('📋 示例1: 验证正确的Roster获取请求');
  Logger.info('─────────────────────────────────────────────────────────────');
  final correctRosterGet = '''
<iq type="get" id="roster_1">
  <query xmlns="jabber:iq:roster"/>
</iq>
''';

  final result1 = validateRosterIQ(correctRosterGet);
  printValidationResult(result1);

  Logger.info('');
  Logger.info('📋 示例2: 验证正确的Roster添加请求');
  Logger.info('─────────────────────────────────────────────────────────────');
  final correctRosterSet = '''
<iq type="set" id="roster_2">
  <query xmlns="jabber:iq:roster">
    <item jid="test@example.com" name="Test User">
      <group>Friends</group>
    </item>
  </query>
</iq>
''';

  final result2 = validateRosterIQ(correctRosterSet);
  printValidationResult(result2);

  Logger.info('');
  Logger.info('📋 示例3: 验证正确的Roster删除请求');
  Logger.info('─────────────────────────────────────────────────────────────');
  final correctRosterDelete = '''
<iq type="set" id="roster_3">
  <query xmlns="jabber:iq:roster">
    <item jid="test@example.com" subscription="remove"/>
  </query>
</iq>
''';

  final result3 = validateRosterIQ(correctRosterDelete);
  printValidationResult(result3);

  Logger.info('');
  Logger.info('📋 示例4: 验证错误的请求（缺少xmlns）');
  Logger.info('─────────────────────────────────────────────────────────────');
  final missingNamespace = '''
<iq type="get" id="roster_4">
  <query/>
</iq>
''';

  final result4 = validateRosterIQ(missingNamespace);
  printValidationResult(result4);

  Logger.info('');
  Logger.info('📋 示例5: 验证错误的item（缺少jid）');
  Logger.info('─────────────────────────────────────────────────────────────');
  final missingJid = '''
<iq type="set" id="roster_5">
  <query xmlns="jabber:iq:roster">
    <item name="Test User"/>
  </query>
</iq>
''';

  final result5 = validateRosterIQ(missingJid);
  printValidationResult(result5);

  Logger.info('');
  Logger.info('📋 示例6: 验证Roster推送');
  Logger.info('─────────────────────────────────────────────────────────────');
  final rosterPush = '''
<iq type="set" from="server.example.com" to="user@example.com/resource" id="roster_push_1">
  <query xmlns="jabber:iq:roster">
    <item jid="friend@example.com" subscription="both" name="My Friend">
      <group>Friends</group>
    </item>
  </query>
</iq>
''';

  final result6 = validateRosterIQ(rosterPush);
  printValidationResult(result6);

  Logger.info('');
  Logger.info('═══════════════════════════════════════════════════════════');
  Logger.info('💡 下一步：在实际Roster操作中捕获XML并验证');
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

/// 验证Roster IQ stanza
ValidationResult validateRosterIQ(String xml) {
  final issues = <Issue>[];

  // 检查1: 必须是IQ stanza
  if (!xml.contains('<iq')) {
    issues.add(Issue(
      severity: Severity.error,
      message: 'Roster操作必须使用IQ stanza',
      reference: 'RFC 6121 Section 2.1 - Syntax and Semantics',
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

  // 检查3: type必须是get或set
  if (!xml.contains('type="get"') && !xml.contains('type="set"')) {
    if (xml.contains('type="result"') || xml.contains('type="error"')) {
      // result和error是响应，这里只验证请求
      issues.add(Issue(
        severity: Severity.info,
        message: '这是IQ响应，不是请求',
        reference: 'RFC 6120 Section 8.2.3',
      ));
    } else {
      issues.add(Issue(
        severity: Severity.error,
        message: 'Roster操作的IQ type必须是"get"或"set"',
        reference: 'RFC 6121 Section 2.1',
      ));
    }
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
      message: 'Roster操作必须包含<query>元素',
      reference: 'RFC 6121 Section 2.1.3',
    ));
    return ValidationResult(issues: issues);
  }

  // 检查6: query元素必须有正确的namespace
  if (!xml.contains('xmlns="jabber:iq:roster"')) {
    issues.add(Issue(
      severity: Severity.error,
      message: 'query元素缺少正确的xmlns属性，必须是"jabber:iq:roster"',
      reference: 'RFC 6121 Section 2.1.3',
    ));
  }

  // 检查7: 如果是set操作，检查item元素
  if (xml.contains('type="set"')) {
    if (xml.contains('<item')) {
      // 检查item的jid属性
      final itemMatches = RegExp(r'<item[^>]*>').allMatches(xml);
      for (final match in itemMatches) {
        final endPos = match.end + 200;
        final itemStr = xml.substring(match.start, endPos > xml.length ? xml.length : endPos).split('</item>')[0];

        // 必须有jid属性
        if (!itemStr.contains('jid=')) {
          issues.add(Issue(
            severity: Severity.error,
            message: '<item>元素必须包含jid属性',
            reference: 'RFC 6121 Section 2.1.4',
          ));
        }

        // 检查subscription属性（如果有）
        if (itemStr.contains('subscription=')) {
          final subMatch = RegExp(r'subscription="([^"]+)"').firstMatch(itemStr);
          if (subMatch != null) {
            final subscription = subMatch.group(1)!;
            final validSubscriptions = ['none', 'to', 'from', 'both', 'remove'];

            if (!validSubscriptions.contains(subscription)) {
              issues.add(Issue(
                severity: Severity.error,
                message: 'subscription属性值无效，必须是: none, to, from, both, 或 remove',
                reference: 'RFC 6121 Section 2.1.4',
              ));
            }

            // 如果是remove，不应该有name或group
            if (subscription == 'remove') {
              if (itemStr.contains('name=')) {
                issues.add(Issue(
                  severity: Severity.warning,
                  message: '删除操作（subscription="remove"）不需要name属性',
                  reference: 'RFC 6121 Section 2.5',
                ));
              }
              if (itemStr.contains('<group>')) {
                issues.add(Issue(
                  severity: Severity.warning,
                  message: '删除操作（subscription="remove"）不需要group元素',
                  reference: 'RFC 6121 Section 2.5',
                ));
              }
            }
          }
        }

        // 检查name属性长度（如果有）
        if (itemStr.contains('name=')) {
          final nameMatch = RegExp(r'name="([^"]*)"').firstMatch(itemStr);
          if (nameMatch != null) {
            final name = nameMatch.group(1)!;
            if (name.isEmpty) {
              issues.add(Issue(
                severity: Severity.warning,
                message: 'name属性不应为空字符串',
                reference: 'RFC 6121 Section 2.1.4',
              ));
            }
          }
        }

        // 检查group元素
        final groupMatches = '<group>'.allMatches(itemStr);
        if (groupMatches.isNotEmpty) {
          // 可以有多个group
          issues.add(Issue(
            severity: Severity.info,
            message: 'item包含${groupMatches.length}个分组',
            reference: 'RFC 6121 Section 2.1.5',
          ));
        }
      }
    } else {
      issues.add(Issue(
        severity: Severity.warning,
        message: 'type="set"的Roster操作通常应包含<item>元素',
        reference: 'RFC 6121 Section 2.1.4',
      ));
    }
  }

  // 检查8: 如果是get操作，query应该是空的
  if (xml.contains('type="get"')) {
    if (xml.contains('<item')) {
      issues.add(Issue(
        severity: Severity.warning,
        message: 'type="get"的Roster请求不应包含<item>元素',
        reference: 'RFC 6121 Section 2.1.3',
      ));
    }
  }

  // 检查9: Roster推送验证（from服务器）
  if (xml.contains('type="set"') && xml.contains('from=')) {
    final fromMatch = RegExp(r'from="([^"]+)"').firstMatch(xml);
    if (fromMatch != null) {
      final from = fromMatch.group(1)!;
      // Roster推送的from应该是用户的bare JID或服务器
      if (from.contains('/')) {
        issues.add(Issue(
          severity: Severity.warning,
          message: 'Roster推送的from属性通常是bare JID，不应包含resource',
          reference: 'RFC 6121 Section 2.1.6',
        ));
      }
    }
  }

  // 检查10: JID格式验证
  if (xml.contains('jid=')) {
    final jidMatches = RegExp(r'jid="([^"]+)"').allMatches(xml);
    for (final match in jidMatches) {
      final jid = match.group(1)!;

      // JID必须包含@
      if (!jid.contains('@')) {
        issues.add(Issue(
          severity: Severity.error,
          message: 'JID格式错误，必须包含@符号: $jid',
          reference: 'RFC 6122 - XMPP Address Format',
        ));
      }

      // Roster item的JID应该是bare JID
      if (jid.contains('/')) {
        issues.add(Issue(
          severity: Severity.warning,
          message: 'Roster item的JID通常应该是bare JID（不包含resource）: $jid',
          reference: 'RFC 6121 Section 2.1.4',
        ));
      }
    }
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
