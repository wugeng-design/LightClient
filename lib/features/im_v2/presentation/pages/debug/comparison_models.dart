/// 数据源对比调试模型
///
/// 用于三数据源对比调试页面的数据模型
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/features/conversations/datasources/conversation_dto.dart';
import '../../../data/features/conversations/datasources/data_source_mode.dart';

/// 单个数据源的加载状态
class DataSourceState {
  const DataSourceState({
    required this.mode,
    required this.conversations,
    this.loadTime,
    this.error,
  });

  /// 数据源模式
  final DataSourceMode mode;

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

/// 三个数据源的对比指标
class ComparisonMetrics {
  const ComparisonMetrics({
    required this.xmpp,
    required this.hybrid,
    required this.api,
    required this.issues,
    this.comparedAt,
  });

  /// XMPP 数据源状态
  final DataSourceState xmpp;

  /// Hybrid 数据源状态
  final DataSourceState hybrid;

  /// API 数据源状态
  final DataSourceState api;

  /// 一致性问题列表
  final List<ConsistencyIssue> issues;

  /// 对比时间
  final DateTime? comparedAt;

  /// 总会话数（取三者最大值）
  int get maxCount => [xmpp.count, hybrid.count, api.count]
      .reduce((a, b) => a > b ? a : b);

  /// 是否全部加载完成
  bool get allLoaded => xmpp.isLoaded && hybrid.isLoaded && api.isLoaded;

  /// 是否有任何加载中
  bool get anyLoading => xmpp.isLoading || hybrid.isLoading || api.isLoading;

  /// 是否数据一致
  bool get isConsistent => issues.isEmpty;

  /// 问题总数
  int get issueCount => issues.length;

  /// 空实例
  static ComparisonMetrics empty = ComparisonMetrics(
    xmpp: DataSourceState(
      mode: DataSourceMode.xmpp,
      conversations: const AsyncValue.loading(),
    ),
    hybrid: DataSourceState(
      mode: DataSourceMode.hybridClassId,
      conversations: const AsyncValue.loading(),
    ),
    api: DataSourceState(
      mode: DataSourceMode.apiIncremental,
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
    this.hybridValue,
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

  /// Hybrid 数据源的值
  final String? hybridValue;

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
/// 用于分析三个数据源之间的差异
class ComparisonAnalyzer {
  const ComparisonAnalyzer();

  /// 分析三个数据源的一致性
  List<ConsistencyIssue> analyze({
    required List<ConversationDto> xmppList,
    required List<ConversationDto> hybridList,
    required List<ConversationDto> apiList,
  }) {
    final issues = <ConsistencyIssue>[];

    // 转换为 Map 便于查找
    final xmppMap = {for (var c in xmppList) c.roomBareJid: c};
    final hybridMap = {for (var c in hybridList) c.roomBareJid: c};
    final apiMap = {for (var c in apiList) c.roomBareJid: c};

    // 收集所有 JID
    final allJids = <String>{
      ...xmppMap.keys,
      ...hybridMap.keys,
      ...apiMap.keys,
    };

    for (final jid in allJids) {
      final xmpp = xmppMap[jid];
      final hybrid = hybridMap[jid];
      final api = apiMap[jid];

      // 检查缺失
      if (xmpp == null && (hybrid != null || api != null)) {
        issues.add(ConsistencyIssue(
          jid: jid,
          type: ConsistencyIssueType.missing,
          description: 'XMPP 数据源缺失该会话',
          hybridValue: hybrid?.name,
          apiValue: api?.name,
        ));
      }

      if (hybrid == null && (xmpp != null || api != null)) {
        issues.add(ConsistencyIssue(
          jid: jid,
          type: ConsistencyIssueType.missing,
          description: 'Hybrid 数据源缺失该会话',
          xmppValue: xmpp?.name,
          apiValue: api?.name,
        ));
      }

      if (api == null && (xmpp != null || hybrid != null)) {
        issues.add(ConsistencyIssue(
          jid: jid,
          type: ConsistencyIssueType.missing,
          description: 'API 数据源缺失该会话',
          xmppValue: xmpp?.name,
          hybridValue: hybrid?.name,
        ));
      }

      // 如果至少两个数据源都有该会话，检查字段差异
      final presentSources = [xmpp, hybrid, api].where((c) => c != null).length;
      if (presentSources >= 2) {
        // 检查名称
        final names = {
          if (xmpp != null) xmpp.name,
          if (hybrid != null) hybrid.name,
          if (api != null) api.name,
        };
        if (names.length > 1) {
          issues.add(ConsistencyIssue(
            jid: jid,
            type: ConsistencyIssueType.nameMismatch,
            description: '名称不一致',
            xmppValue: xmpp?.name,
            hybridValue: hybrid?.name,
            apiValue: api?.name,
          ));
        }

        // 检查成员数
        final memberCounts = {
          if (xmpp?.memberCount != null) xmpp!.memberCount,
          if (hybrid?.memberCount != null) hybrid!.memberCount,
          if (api?.memberCount != null) api!.memberCount,
        };
        if (memberCounts.length > 1) {
          issues.add(ConsistencyIssue(
            jid: jid,
            type: ConsistencyIssueType.memberCountMismatch,
            description: '成员数不一致',
            xmppValue: xmpp?.memberCount?.toString(),
            hybridValue: hybrid?.memberCount?.toString(),
            apiValue: api?.memberCount?.toString(),
          ));
        }

        // 检查角色
        final roles = {
          if (xmpp != null) xmpp.myRole,
          if (hybrid != null) hybrid.myRole,
          if (api != null) api.myRole,
        };
        if (roles.length > 1) {
          issues.add(ConsistencyIssue(
            jid: jid,
            type: ConsistencyIssueType.roleMismatch,
            description: '我的角色不一致',
            xmppValue: xmpp?.myRole.toString(),
            hybridValue: hybrid?.myRole.toString(),
            apiValue: api?.myRole.toString(),
          ));
        }
      }
    }

    return issues;
  }
}
