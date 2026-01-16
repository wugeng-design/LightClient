/// 数据源对比调试模型
///
/// 用于 XMPP 本地数据 vs API 原始数据 对比调试页面的数据模型
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/features/conversations/datasources/conversation_dto.dart';

/// 单个数据源的加载状态
class DataSourceState {
  const DataSourceState({
    required this.name,
    required this.conversations,
    this.loadTime,
    this.error,
  });

  /// 数据源名称（XMPP / API）
  final String name;

  /// 会话列表（异步状态）
  final AsyncValue<List<ConversationDto>> conversations;

  /// 加载耗时
  final Duration? loadTime;

  /// 错误信息
  final String? error;

  /// 会话数量
  int get count => conversations.valueOrNull?.length ?? 0;

  /// 是否加载中
  bool get isLoading => conversations.isLoading;

  /// 是否有错误
  bool get hasError => conversations.hasError;

  /// 是否加载完成
  bool get isLoaded => conversations.hasValue;
}

/// 两个数据源的对比指标
class ComparisonMetrics {
  const ComparisonMetrics({
    required this.xmpp,
    required this.api,
    required this.issues,
    this.comparedAt,
  });

  /// XMPP 本地数据源状态
  final DataSourceState xmpp;

  /// API 原始数据源状态
  final DataSourceState api;

  /// 一致性问题列表
  final List<ConsistencyIssue> issues;

  /// 对比时间
  final DateTime? comparedAt;

  /// 总会话数（取两者最大值）
  int get maxCount => [xmpp.count, api.count]
      .reduce((a, b) => a > b ? a : b);

  /// 是否全部加载完成
  bool get allLoaded => xmpp.isLoaded && api.isLoaded;

  /// 是否有任何加载中
  bool get anyLoading => xmpp.isLoading || api.isLoading;

  /// 是否数据一致
  bool get isConsistent => issues.isEmpty;

  /// 问题总数
  int get issueCount => issues.length;

  /// 空实例
  static ComparisonMetrics empty = ComparisonMetrics(
    xmpp: DataSourceState(
      name: 'XMPP',
      conversations: const AsyncValue.loading(),
    ),
    api: DataSourceState(
      name: 'API',
      conversations: const AsyncValue.loading(),
    ),
    issues: const [],
  );
}

/// 一致性问题
class ConsistencyIssue {
  const ConsistencyIssue({
    required this.jid,
    required this.type,
    required this.description,
    this.xmppValue,
    this.apiValue,
  });

  /// 会话 JID
  final String jid;

  /// 问题类型
  final ConsistencyIssueType type;

  /// 问题描述
  final String description;

  /// XMPP 数据源的值
  final String? xmppValue;

  /// API 数据源的值
  final String? apiValue;

  @override
  String toString() => 'ConsistencyIssue($jid: $description)';
}

/// 一致性问题类型
enum ConsistencyIssueType {
  /// 会话缺失（某个数据源没有该会话）
  missing('缺失会话'),

  /// 多余会话（某个数据源多了会话）
  extra('多余会话'),

  /// 名称不一致
  nameMismatch('名称不一致'),

  /// 成员数不一致
  memberCountMismatch('成员数不一致'),

  /// 角色不一致
  roleMismatch('角色不一致'),

  /// 其他字段不一致
  fieldMismatch('字段不一致');

  const ConsistencyIssueType(this.displayName);

  /// 显示名称
  final String displayName;
}

/// 对比分析器
///
/// 用于分析 XMPP 和 API 两个数据源之间的差异
class ComparisonAnalyzer {
  const ComparisonAnalyzer();

  /// 分析两个数据源的一致性
  List<ConsistencyIssue> analyze({
    required List<ConversationDto> xmppList,
    required List<ConversationDto> apiList,
  }) {
    final issues = <ConsistencyIssue>[];

    // 转换为 Map 便于查找（统一使用小写 JID 进行匹配）
    final xmppMap = {for (var c in xmppList) c.roomBareJid.toLowerCase(): c};
    final apiMap = {for (var c in apiList) c.roomBareJid.toLowerCase(): c};

    // 收集所有 JID
    final allJids = <String>{
      ...xmppMap.keys,
      ...apiMap.keys,
    };

    for (final jid in allJids) {
      final xmpp = xmppMap[jid];
      final api = apiMap[jid];

      // 检查缺失
      if (xmpp == null && api != null) {
        issues.add(ConsistencyIssue(
          jid: jid,
          type: ConsistencyIssueType.missing,
          description: 'XMPP 本地数据缺失该会话',
          apiValue: api.name,
        ));
      }

      if (api == null && xmpp != null) {
        issues.add(ConsistencyIssue(
          jid: jid,
          type: ConsistencyIssueType.missing,
          description: 'API 数据缺失该会话',
          xmppValue: xmpp.name,
        ));
      }

      // 如果两个数据源都有该会话，检查字段差异
      if (xmpp != null && api != null) {
        // 检查名称
        if (xmpp.name != api.name) {
          issues.add(ConsistencyIssue(
            jid: jid,
            type: ConsistencyIssueType.nameMismatch,
            description: '名称不一致',
            xmppValue: xmpp.name,
            apiValue: api.name,
          ));
        }

        // 检查成员数（XMPP 通常没有成员数，跳过此项）
        // if (xmpp.memberCount != api.memberCount) { ... }

        // 检查角色（XMPP 通常没有角色信息，跳过此项）
        // if (xmpp.myRole != api.myRole) { ... }
      }
    }

    return issues;
  }
}
