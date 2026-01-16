import 'conversation_dto.dart';
import 'data_source_mode.dart';
import 'member_dto.dart';

/// 会话列表数据源抽象接口
///
/// 定义会话列表数据获取的统一契约，支持三种数据源模式：
/// - xmpp: 纯 XMPP（完全基于 Bookmarks）
/// - hybridClassId: classId + XMPP（当前实现）
/// - apiIncremental: 全 API 增量混合（目标模式）
///
/// 设计目标：
/// - 运行时可切换数据源
/// - 支持多数据源一致性验证
/// - 渐进式迁移到全 API 模式
///
/// 使用方式：
/// ```dart
/// final dataSource = ref.watch(conversationListDataSourceProvider);
/// final conversations = await dataSource.fetchConversations();
/// ```
abstract class ConversationListDataSource {
  /// 数据源模式
  DataSourceMode get mode;

  // ===========================================================================
  // 会话列表操作
  // ===========================================================================

  /// 获取初始会话列表
  ///
  /// 从远程数据源获取会话列表（首次加载或强制刷新时使用）
  ///
  /// 返回会话列表（包含业务扩展字段）
  /// 抛出异常时返回空列表或 rethrow
  Future<List<ConversationDto>> fetchConversations();

  /// 监听会话列表变化（响应式）
  ///
  /// 返回会话列表 Stream，当数据变化时自动推送
  /// 包含本地数据（lastMessage、unreadCount、draft 等）
  ///
  /// 注意：不同数据源实现方式不同
  /// - xmpp/hybridClassId: 基于本地数据库 Stream
  /// - apiIncremental: 本地 Stream + 实时更新合并
  Stream<List<ConversationDto>> watchConversations();

  /// 通过 JID 获取群信息
  ///
  /// 当 XMPP 发现新群（收到消息但本地无记录）时调用
  /// 用于补充业务信息（名称、类型、社区等）
  ///
  /// [roomBareJid] 群 JID
  /// 返回会话信息，不存在则返回 null
  Future<ConversationDto?> fetchConversationByJid(String roomBareJid);

  // ===========================================================================
  // 群成员操作
  // ===========================================================================

  /// 获取群成员列表
  ///
  /// [conversationId] 会话业务ID（非 JID）
  /// [version] 版本号（用于增量同步，null 返回全量）
  /// [page] 页码（默认 1）
  /// [pageSize] 每页数量（默认 20）
  ///
  /// 返回成员同步结果（包含版本号和分页信息）
  Future<MemberSyncResult> fetchMembers({
    required int conversationId,
    int? version,
    int page = 1,
    int pageSize = 20,
  });

  // ===========================================================================
  // 同步操作
  // ===========================================================================

  /// 同步到本地数据库
  ///
  /// 将远程获取的会话列表同步到本地数据库
  /// 返回同步结果统计
  ///
  /// [conversations] 要同步的会话列表
  Future<DataSourceSyncResult> syncToLocal(List<ConversationDto> conversations);

  /// 强制刷新
  ///
  /// 清除缓存并重新从远程获取数据
  /// 返回刷新后的会话列表
  Future<List<ConversationDto>> forceRefresh();

  /// 隐藏会话（从列表移除，但不退出群）
  ///
  /// 用于左滑删除功能：
  /// - 从会话列表中隐藏指定会话
  /// - 用户仍在群中（群聊）或仍可接收消息（单聊）
  /// - 收到新消息时会话会重新出现
  ///
  /// [conversationBareJid] 会话 JID
  void hideConversation(String conversationBareJid);

  // ===========================================================================
  // 生命周期
  // ===========================================================================

  /// 释放资源
  void dispose();
}

// =============================================================================
// 同步结果
// =============================================================================

/// 同步结果
class DataSourceSyncResult {
  const DataSourceSyncResult({
    required this.success,
    required this.totalCount,
    required this.newCount,
    required this.updatedCount,
    required this.deletedCount,
    required this.duration,
    this.error,
  });

  /// 是否成功
  final bool success;

  /// 总数
  final int totalCount;

  /// 新增数量
  final int newCount;

  /// 更新数量
  final int updatedCount;

  /// 删除数量
  final int deletedCount;

  /// 耗时
  final Duration duration;

  /// 错误信息（失败时）
  final String? error;

  /// 成功结果
  factory DataSourceSyncResult.success({
    required int totalCount,
    required int newCount,
    required int updatedCount,
    required int deletedCount,
    required Duration duration,
  }) {
    return DataSourceSyncResult(
      success: true,
      totalCount: totalCount,
      newCount: newCount,
      updatedCount: updatedCount,
      deletedCount: deletedCount,
      duration: duration,
    );
  }

  /// 失败结果
  factory DataSourceSyncResult.failure({
    required String error,
    required Duration duration,
  }) {
    return DataSourceSyncResult(
      success: false,
      totalCount: 0,
      newCount: 0,
      updatedCount: 0,
      deletedCount: 0,
      duration: duration,
      error: error,
    );
  }

  /// 空结果（无操作）
  static const empty = DataSourceSyncResult(
    success: true,
    totalCount: 0,
    newCount: 0,
    updatedCount: 0,
    deletedCount: 0,
    duration: Duration.zero,
  );

  @override
  String toString() => success
      ? 'DataSourceSyncResult(total: $totalCount, new: $newCount, updated: $updatedCount, deleted: $deletedCount)'
      : 'DataSourceSyncResult(failed: $error)';
}

// =============================================================================
// 一致性验证
// =============================================================================

/// 一致性验证器
///
/// 用于对比两个数据源的会话列表差异
/// 支持灰度发布时的数据一致性监控
class ConsistencyValidator {
  const ConsistencyValidator();

  /// 对比两个数据源的会话列表
  ///
  /// [primary] 主数据源
  /// [reference] 参考数据源
  ///
  /// 返回一致性报告
  Future<ConsistencyReport> validate(
    ConversationListDataSource primary,
    ConversationListDataSource reference,
  ) async {
    final stopwatch = Stopwatch()..start();

    try {
      final primaryList = await primary.fetchConversations();
      final referenceList = await reference.fetchConversations();

      // 转为 Map 便于查找
      final primaryMap = {for (var c in primaryList) c.roomBareJid: c};
      final referenceMap = {for (var c in referenceList) c.roomBareJid: c};

      // 找出差异
      final missingInPrimary = <String>[];
      final missingInReference = <String>[];
      final fieldMismatches = <FieldMismatch>[];

      // 检查 reference 中有但 primary 中没有的
      for (final jid in referenceMap.keys) {
        if (!primaryMap.containsKey(jid)) {
          missingInPrimary.add(jid);
        }
      }

      // 检查 primary 中有但 reference 中没有的
      for (final jid in primaryMap.keys) {
        if (!referenceMap.containsKey(jid)) {
          missingInReference.add(jid);
        }
      }

      // 检查字段差异
      for (final jid in primaryMap.keys) {
        if (referenceMap.containsKey(jid)) {
          final p = primaryMap[jid]!;
          final r = referenceMap[jid]!;

          if (p.name != r.name) {
            fieldMismatches.add(FieldMismatch(
              jid: jid,
              field: 'name',
              primaryValue: p.name,
              referenceValue: r.name,
            ));
          }

          if (p.memberCount != r.memberCount) {
            fieldMismatches.add(FieldMismatch(
              jid: jid,
              field: 'memberCount',
              primaryValue: p.memberCount?.toString() ?? 'null',
              referenceValue: r.memberCount?.toString() ?? 'null',
            ));
          }

          if (p.myRole != r.myRole) {
            fieldMismatches.add(FieldMismatch(
              jid: jid,
              field: 'myRole',
              primaryValue: p.myRole.toString(),
              referenceValue: r.myRole.toString(),
            ));
          }
        }
      }

      stopwatch.stop();

      return ConsistencyReport(
        primaryMode: primary.mode,
        referenceMode: reference.mode,
        primaryCount: primaryList.length,
        referenceCount: referenceList.length,
        missingInPrimary: missingInPrimary,
        missingInReference: missingInReference,
        fieldMismatches: fieldMismatches,
        duration: stopwatch.elapsed,
      );
    } catch (e) {
      stopwatch.stop();
      return ConsistencyReport.error(
        primaryMode: primary.mode,
        referenceMode: reference.mode,
        error: e.toString(),
        duration: stopwatch.elapsed,
      );
    }
  }
}

/// 一致性报告
class ConsistencyReport {
  const ConsistencyReport({
    required this.primaryMode,
    required this.referenceMode,
    required this.primaryCount,
    required this.referenceCount,
    required this.missingInPrimary,
    required this.missingInReference,
    required this.fieldMismatches,
    required this.duration,
    this.error,
  });

  /// 主数据源模式
  final DataSourceMode primaryMode;

  /// 参考数据源模式
  final DataSourceMode referenceMode;

  /// 主数据源会话数
  final int primaryCount;

  /// 参考数据源会话数
  final int referenceCount;

  /// 主数据源缺失的 JID
  final List<String> missingInPrimary;

  /// 参考数据源缺失的 JID
  final List<String> missingInReference;

  /// 字段不匹配列表
  final List<FieldMismatch> fieldMismatches;

  /// 耗时
  final Duration duration;

  /// 错误信息
  final String? error;

  /// 是否一致
  bool get isConsistent =>
      error == null &&
      missingInPrimary.isEmpty &&
      missingInReference.isEmpty &&
      fieldMismatches.isEmpty;

  /// 差异总数
  int get totalDifferences =>
      missingInPrimary.length +
      missingInReference.length +
      fieldMismatches.length;

  /// 错误报告
  factory ConsistencyReport.error({
    required DataSourceMode primaryMode,
    required DataSourceMode referenceMode,
    required String error,
    required Duration duration,
  }) {
    return ConsistencyReport(
      primaryMode: primaryMode,
      referenceMode: referenceMode,
      primaryCount: 0,
      referenceCount: 0,
      missingInPrimary: const [],
      missingInReference: const [],
      fieldMismatches: const [],
      duration: duration,
      error: error,
    );
  }

  @override
  String toString() {
    if (error != null) {
      return 'ConsistencyReport(error: $error)';
    }
    return 'ConsistencyReport('
        '${primaryMode.name} vs ${referenceMode.name}, '
        'primary: $primaryCount, reference: $referenceCount, '
        'differences: $totalDifferences, '
        'consistent: $isConsistent)';
  }
}

/// 字段不匹配
class FieldMismatch {
  const FieldMismatch({
    required this.jid,
    required this.field,
    required this.primaryValue,
    required this.referenceValue,
  });

  /// 会话 JID
  final String jid;

  /// 字段名
  final String field;

  /// 主数据源值
  final String primaryValue;

  /// 参考数据源值
  final String referenceValue;

  @override
  String toString() =>
      'FieldMismatch(jid: $jid, $field: "$primaryValue" vs "$referenceValue")';
}
