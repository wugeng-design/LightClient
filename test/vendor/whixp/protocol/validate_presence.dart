#!/usr/bin/env dart

/// whixp协议验证器 - Presence格式
///
/// 功能：验证whixp生成的presence相关XML是否符合XMPP规范
/// 规范：RFC 6121 (XMPP IM)
///
/// 验证内容：
/// 1. Presence stanza基本结构
/// 2. Presence type属性
/// 3. Show子元素
/// 4. Status子元素
/// 5. Priority子元素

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
  Logger.info('🔍 whixp Presence协议验证器');
  Logger.info('═══════════════════════════════════════════════════════════');
  Logger.info('');

  // 示例1: 验证正确的available presence
  Logger.info('📋 示例1: 验证正确的available presence');
  Logger.info('─────────────────────────────────────────────────────────────');
  final correctAvailable = '''
<presence from="test1@114.55.60.47/mobile" id="pres_1">
  <show>chat</show>
  <status>Available for chat</status>
  <priority>0</priority>
</presence>
''';

  final result1 = validatePresence(correctAvailable);
  printValidationResult(result1);

  Logger.info('');
  Logger.info('📋 示例2: 验证away presence');
  Logger.info('─────────────────────────────────────────────────────────────');
  final awayPresence = '''
<presence from="test1@114.55.60.47/mobile" id="pres_2">
  <show>away</show>
  <status>Away from keyboard</status>
</presence>
''';

  final result2 = validatePresence(awayPresence);
  printValidationResult(result2);

  Logger.info('');
  Logger.info('📋 示例3: 验证dnd (do not disturb) presence');
  Logger.info('─────────────────────────────────────────────────────────────');
  final dndPresence = '''
<presence from="test1@114.55.60.47/mobile" id="pres_3">
  <show>dnd</show>
  <status>正在开会，请勿打扰</status>
</presence>
''';

  final result3 = validatePresence(dndPresence);
  printValidationResult(result3);

  Logger.info('');
  Logger.info('📋 示例4: 验证unavailable presence');
  Logger.info('─────────────────────────────────────────────────────────────');
  final unavailablePresence = '''
<presence from="test1@114.55.60.47/mobile" type="unavailable" id="pres_4"/>
''';

  final result4 = validatePresence(unavailablePresence);
  printValidationResult(result4);

  Logger.info('');
  Logger.info('📋 示例5: 验证错误的show值');
  Logger.info('─────────────────────────────────────────────────────────────');
  final invalidShow = '''
<presence from="test1@114.55.60.47/mobile" id="pres_5">
  <show>busy</show>
</presence>
''';

  final result5 = validatePresence(invalidShow);
  printValidationResult(result5);

  Logger.info('');
  Logger.info('📋 示例6: 验证probe presence (查询状态)');
  Logger.info('─────────────────────────────────────────────────────────────');
  final probePresence = '''
<presence from="test1@114.55.60.47" to="test2@114.55.60.47" type="probe" id="pres_6"/>
''';

  final result6 = validatePresence(probePresence);
  printValidationResult(result6);

  Logger.info('');
  Logger.info('═══════════════════════════════════════════════════════════');
  Logger.info('💡 下一步：在实际presence广播中捕获XML并验证');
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

/// 验证Presence stanza
ValidationResult validatePresence(String xml) {
  final issues = <Issue>[];

  // 检查1: 必须包含presence元素
  if (!xml.contains('<presence')) {
    issues.add(Issue(
      severity: Severity.error,
      message: '缺少<presence>元素',
      reference: 'RFC 6121 Section 4.1 - Presence Syntax',
    ));
    return ValidationResult(issues: issues);
  }

  // 检查2: 如果包含type属性，验证其值
  if (xml.contains('type=')) {
    final validTypes = ['error', 'probe', 'subscribe', 'subscribed', 'unavailable', 'unsubscribe', 'unsubscribed'];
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
        message: 'type属性值无效，必须是: error, probe, subscribe, subscribed, unavailable, unsubscribe, 或 unsubscribed',
        reference: 'RFC 6121 Section 4.7.1 - Type Attribute',
      ));
    }
  }

  // 检查3: 如果包含show元素，验证其值
  if (xml.contains('<show>')) {
    final showMatch = RegExp(r'<show>(.*?)</show>').firstMatch(xml);
    if (showMatch != null) {
      final showValue = showMatch.group(1)!;
      final validShows = ['away', 'chat', 'dnd', 'xa'];

      if (!validShows.contains(showValue)) {
        issues.add(Issue(
          severity: Severity.error,
          message: 'show值无效，必须是: away, chat, dnd, 或 xa',
          reference: 'RFC 6121 Section 4.7.2 - Show Element',
        ));
      }
    }
  }

  // 检查4: 如果是unavailable，不应该包含show
  if (xml.contains('type="unavailable"') && xml.contains('<show>')) {
    issues.add(Issue(
      severity: Severity.error,
      message: 'unavailable presence不应包含<show>元素',
      reference: 'RFC 6121 Section 4.7.2',
    ));
  }

  // 检查5: 如果包含priority，验证其值
  if (xml.contains('<priority>')) {
    final priorityMatch = RegExp(r'<priority>(.*?)</priority>').firstMatch(xml);
    if (priorityMatch != null) {
      final priorityStr = priorityMatch.group(1)!;
      try {
        final priorityValue = int.parse(priorityStr);
        if (priorityValue < -128 || priorityValue > 127) {
          issues.add(Issue(
            severity: Severity.error,
            message: 'priority值必须在-128到127之间，当前值: $priorityValue',
            reference: 'RFC 6121 Section 4.7.3 - Priority Element',
          ));
        }
      } catch (e) {
        issues.add(Issue(
          severity: Severity.error,
          message: 'priority值必须是整数',
          reference: 'RFC 6121 Section 4.7.3',
        ));
      }
    }
  }

  // 检查6: 验证status元素（可以有多个，支持多语言）
  final statusCount = '<status>'.allMatches(xml).length;
  if (statusCount > 1) {
    // 如果有多个status，应该有不同的xml:lang属性
    if (!xml.contains('xml:lang=')) {
      issues.add(Issue(
        severity: Severity.warning,
        message: '有多个<status>元素但缺少xml:lang属性，建议为多语言status添加语言标识',
        reference: 'RFC 6121 Section 4.7.4 - Status Element',
      ));
    }
  }

  // 检查7: 应该包含from属性
  if (!xml.contains('from=')) {
    issues.add(Issue(
      severity: Severity.info,
      message: '缺少from属性（服务器通常会自动添加）',
      reference: 'RFC 6121 Section 4.7',
    ));
  }

  // 检查8: JID格式验证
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

  // 检查9: 验证XML结构完整
  if (!xml.contains('/>') && !xml.contains('</presence>')) {
    issues.add(Issue(
      severity: Severity.error,
      message: 'XML结构不完整，<presence>标签未正确闭合',
      reference: 'XML 1.0 - Well-Formed Document',
    ));
  }

  // 检查10: subscription相关的type应该有to属性
  if (xml.contains('type="subscribe"') ||
      xml.contains('type="subscribed"') ||
      xml.contains('type="unsubscribe"') ||
      xml.contains('type="unsubscribed"')) {
    if (!xml.contains('to=')) {
      issues.add(Issue(
        severity: Severity.error,
        message: 'subscription相关的presence必须包含to属性',
        reference: 'RFC 6121 Section 3 - Exchanging Presence Information',
      ));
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
