#!/usr/bin/env dart

/// whixp协议验证器 - 示例实现
///
/// 功能：验证whixp生成的XML是否符合XMPP规范
///
/// 使用方法：
///   dart protocol_validator_example.dart

import 'package:arise_edx/core/logging/logger.dart';

void main() {
  Logger.info('═══════════════════════════════════════════════════════════');
  Logger.info('🔍 whixp协议验证器 - 示例实现');
  Logger.info('═══════════════════════════════════════════════════════════');
  Logger.info('');

  // 示例1: 验证正确的MAM 2.0查询
  Logger.info('📋 示例1: 验证正确的MAM 2.0查询');
  Logger.info('─────────────────────────────────────────────────────────────');
  final correctMAM = '''
<iq type="set" id="mam_123">
  <query xmlns="urn:xmpp:mam:2">
    <x xmlns="jabber:x:data" type="submit">
      <field var="FORM_TYPE" type="hidden">
        <value>urn:xmpp:mam:2</value>
      </field>
      <field var="with">
        <value>test@example.com</value>
      </field>
    </x>
    <set xmlns="http://jabber.org/protocol/rsm">
      <max>50</max>
    </set>
  </query>
</iq>
''';

  final result1 = validateMAMQuery(correctMAM);
  printValidationResult(result1);

  Logger.info('');
  Logger.info('📋 示例2: 验证错误的MAM查询（whixp bug）');
  Logger.info('─────────────────────────────────────────────────────────────');
  final buggyMAM = '''
<iq type="get" id="mam_123">
  <query xmlns="urn:xmpp:mam:2">
    <with>test@example.com</with>
    <set xmlns="http://jabber.org/protocol/rsm">
      <max>50</max>
    </set>
  </query>
</iq>
''';

  final result2 = validateMAMQuery(buggyMAM);
  printValidationResult(result2);

  Logger.info('');
  Logger.info('═══════════════════════════════════════════════════════════');
  Logger.info('💡 下一步：扩展验证器支持更多XMPP功能');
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

/// 验证MAM查询
ValidationResult validateMAMQuery(String xml) {
  final issues = <Issue>[];

  // 检查1: IQ type必须是"set"
  if (xml.contains('type="get"')) {
    issues.add(Issue(
      severity: Severity.error,
      message: 'MAM查询必须使用type="set"，但发现type="get"',
      reference: 'XEP-0313 Section 3.1 - "Clients MUST use IQ of type set"',
    ));
  } else if (!xml.contains('type="set"')) {
    issues.add(Issue(
      severity: Severity.error,
      message: 'MAM查询缺少type属性',
      reference: 'XEP-0313 Section 3.1',
    ));
  }

  // 检查2: 必须包含X-Data表单
  if (!xml.contains('<x xmlns="jabber:x:data"')) {
    issues.add(Issue(
      severity: Severity.error,
      message: 'MAM查询必须包含X-Data表单 (<x xmlns="jabber:x:data">)',
      reference: 'XEP-0313 Section 3.1 - "Form fields are specified in a data form"',
    ));
  } else {
    // 检查3: X-Data表单必须有type="submit"
    if (!xml.contains('type="submit"')) {
      issues.add(Issue(
        severity: Severity.error,
        message: 'X-Data表单必须包含type="submit"属性',
        reference: 'XEP-0004 Section 3.2 - Form Types',
      ));
    }

    // 检查4: 必须包含FORM_TYPE字段且有var属性
    if (!xml.contains('var="FORM_TYPE"')) {
      issues.add(Issue(
        severity: Severity.error,
        message: 'X-Data表单必须包含FORM_TYPE字段，且必须有var="FORM_TYPE"属性',
        reference: 'XEP-0313 Section 3.1 - "The form MUST include a hidden field named FORM_TYPE"',
      ));
    } else {
      // 检查5: FORM_TYPE的值必须是urn:xmpp:mam:2
      if (!xml.contains('<value>urn:xmpp:mam:2</value>')) {
        issues.add(Issue(
          severity: Severity.error,
          message: 'FORM_TYPE字段的值必须是"urn:xmpp:mam:2"',
          reference: 'XEP-0313 Section 3.1',
        ));
      }
    }

    // 检查6: with参数应该使用field格式
    if (xml.contains('<with>') && !xml.contains('var="with"')) {
      issues.add(Issue(
        severity: Severity.error,
        message: 'with参数应该使用X-Data field格式 (<field var="with">)，而不是<with>元素',
        reference: 'XEP-0313 Section 3.1',
      ));
    }
  }

  // 检查7: 建议包含RSM
  if (!xml.contains('xmlns="http://jabber.org/protocol/rsm"')) {
    issues.add(Issue(
      severity: Severity.warning,
      message: '建议包含RSM (Result Set Management) 用于分页',
      reference: 'XEP-0313 Section 3.6 - "Paging through results"',
    ));
  }

  return ValidationResult(issues: issues);
}

/// 打印验证结果
void printValidationResult(ValidationResult result) {
  if (result.isValid) {
    Logger.info('✅ 验证通过：XML符合XEP-0313规范');
  } else {
    Logger.info('❌ 验证失败：发现 ${result.errorCount} 个错误, ${result.warningCount} 个警告');
    Logger.info('');

    for (final issue in result.issues) {
      final icon = issue.severity == Severity.error
          ? '❌'
          : issue.severity == Severity.warning
              ? '⚠️'
              : 'ℹ️';

      Logger.info('$icon ${issue.severity.name.toUpperCase()}: ${issue.message}');
      Logger.info('   📖 规范: ${issue.reference}');
      Logger.info('');
    }
  }
}
