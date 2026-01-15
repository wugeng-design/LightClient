import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/logging/im_logger.dart';
import '../../../../presentation/providers/conversation/conversation_provider.dart'
    show
        apiUsersDaoProvider,
        contactRepositoryProvider,
        conversationRepositoryProvider,
        groupsDaoProvider,
        vCardsDaoProvider;
import '../../../../presentation/providers/infrastructure/api_data_providers.dart'
    show apiGroupsDaoRequiredProvider;
import '../../../../presentation/providers/user/im_session_provider.dart'
    show imUserIdProvider;
import '../../../../presentation/providers/user/im_user_info_provider.dart'
    show imUserInfoServiceProvider;
import 'api_conversation_list_source.dart';
import 'conversation_list_data_source.dart';
import 'conversation_list_data_source_provider.dart';
import 'data_source_mode.dart';
import 'hybrid_conversation_list_source.dart';
import 'xmpp_conversation_list_source.dart';

/// 一致性验证服务
///
/// 用于灰度发布时验证不同数据源的数据一致性
///
/// 功能：
/// - 采样控制：根据配置的采样率决定是否执行验证
/// - 数据源对比：对比主数据源和参考数据源的会话列表
/// - 结果上报：记录验证结果到日志/监控系统
///
/// 使用场景：
/// - 切换到新数据源模式前，验证数据一致性
/// - 灰度发布时监控数据质量
/// - 问题排查时定位数据差异
///
/// 使用方式：
/// ```dart
/// final service = ref.watch(consistencyValidationServiceProvider);
/// await service.validateIfNeeded();
/// ```
class ConsistencyValidationService {
  ConsistencyValidationService({
    required this.enabled,
    required this.sampleRate,
    required this.primaryMode,
    required this.createDataSource,
  });

  /// 是否启用验证
  final bool enabled;

  /// 采样率 (0.0 - 1.0)
  final double sampleRate;

  /// 主数据源模式
  final DataSourceMode primaryMode;

  /// 数据源工厂函数
  final ConversationListDataSource Function(DataSourceMode mode) createDataSource;

  /// 随机数生成器
  final Random _random = Random();

  /// 验证器实例
  final ConsistencyValidator _validator = const ConsistencyValidator();

  /// 日志标签
  static const String _tag = 'ConsistencyValidation';

  // ===========================================================================
  // 公共 API
  // ===========================================================================

  /// 如果条件满足，执行一致性验证
  ///
  /// 条件：
  /// 1. 验证功能已启用
  /// 2. 采样命中（根据 sampleRate）
  /// 3. 有合适的参考数据源
  ///
  /// 返回验证报告，未执行则返回 null
  Future<ConsistencyReport?> validateIfNeeded() async {
    // 检查是否启用
    if (!enabled) {
      imLog('⏭️ 一致性验证未启用', tag: _tag);
      return null;
    }

    // 采样检查
    if (!_shouldSample()) {
      imLog('⏭️ 未命中采样 (rate=$sampleRate)', tag: _tag);
      return null;
    }

    // 确定参考数据源
    final referenceMode = _getReferenceMode();
    if (referenceMode == null) {
      imLog('⏭️ 无可用参考数据源', tag: _tag);
      return null;
    }

    // 执行验证
    return await validate(primaryMode, referenceMode);
  }

  /// 执行一致性验证
  ///
  /// [primaryMode] 主数据源模式
  /// [referenceMode] 参考数据源模式
  ///
  /// 返回验证报告
  Future<ConsistencyReport> validate(
    DataSourceMode primaryMode,
    DataSourceMode referenceMode,
  ) async {
    imLog(
      '🔍 开始一致性验证: ${primaryMode.name} vs ${referenceMode.name}',
      tag: _tag,
    );

    try {
      // 创建数据源
      final primary = createDataSource(primaryMode);
      final reference = createDataSource(referenceMode);

      // 执行验证
      final report = await _validator.validate(primary, reference);

      // 记录结果
      _logReport(report);

      // 清理数据源
      primary.dispose();
      reference.dispose();

      return report;
    } catch (e, stack) {
      imLogError('一致性验证失败', tag: _tag, error: e, stackTrace: stack);

      return ConsistencyReport.error(
        primaryMode: primaryMode,
        referenceMode: referenceMode,
        error: e.toString(),
        duration: Duration.zero,
      );
    }
  }

  /// 强制执行验证（忽略采样）
  ///
  /// 用于手动触发验证（如开发者工具）
  Future<ConsistencyReport?> forceValidate() async {
    if (!enabled) {
      imLogWarn('一致性验证未启用，无法强制执行', tag: _tag);
      return null;
    }

    final referenceMode = _getReferenceMode();
    if (referenceMode == null) {
      imLogWarn('无可用参考数据源', tag: _tag);
      return null;
    }

    return await validate(primaryMode, referenceMode);
  }

  // ===========================================================================
  // 私有方法
  // ===========================================================================

  /// 判断是否命中采样
  bool _shouldSample() {
    if (sampleRate >= 1.0) return true;
    if (sampleRate <= 0.0) return false;
    return _random.nextDouble() < sampleRate;
  }

  /// 获取参考数据源模式
  ///
  /// 策略：
  /// - apiIncremental → hybridClassId（参考当前稳定实现）
  /// - hybridClassId → xmpp（参考纯 XMPP 数据）
  /// - xmpp → null（无参考）
  DataSourceMode? _getReferenceMode() {
    switch (primaryMode) {
      case DataSourceMode.apiIncremental:
        return DataSourceMode.hybridClassId;
      case DataSourceMode.hybridClassId:
        return DataSourceMode.xmpp;
      case DataSourceMode.xmpp:
        return null;
    }
  }

  /// 记录验证报告
  void _logReport(ConsistencyReport report) {
    if (report.error != null) {
      imLogError('❌ 验证失败: ${report.error}', tag: _tag);
      return;
    }

    if (report.isConsistent) {
      imLogSuccess(
        '✅ 数据一致 (${report.primaryMode.name} vs ${report.referenceMode.name})',
        tag: _tag,
      );
      imLog(
        '   primary: ${report.primaryCount}, reference: ${report.referenceCount}, duration: ${report.duration.inMilliseconds}ms',
        tag: _tag,
      );
    } else {
      imLogWarn(
        '⚠️ 发现数据差异 (${report.totalDifferences} 项)',
        tag: _tag,
      );
      imLog(
        '   模式: ${report.primaryMode.name} vs ${report.referenceMode.name}',
        tag: _tag,
      );
      imLog(
        '   数量: primary=${report.primaryCount}, reference=${report.referenceCount}',
        tag: _tag,
      );

      // 记录缺失的会话
      if (report.missingInPrimary.isNotEmpty) {
        imLogWarn(
          '   主数据源缺失: ${_truncateList(report.missingInPrimary)}',
          tag: _tag,
        );
      }
      if (report.missingInReference.isNotEmpty) {
        imLogWarn(
          '   参考数据源缺失: ${_truncateList(report.missingInReference)}',
          tag: _tag,
        );
      }

      // 记录字段差异（限制数量）
      if (report.fieldMismatches.isNotEmpty) {
        final displayed = report.fieldMismatches.take(5).toList();
        for (final mismatch in displayed) {
          imLogWarn(
            '   字段差异: ${mismatch.jid} - ${mismatch.field}: "${mismatch.primaryValue}" vs "${mismatch.referenceValue}"',
            tag: _tag,
          );
        }
        if (report.fieldMismatches.length > 5) {
          imLogWarn(
            '   ... 还有 ${report.fieldMismatches.length - 5} 项差异',
            tag: _tag,
          );
        }
      }

      // 上报指标
      _reportMetrics(report);
    }
  }

  /// 截断列表用于日志显示
  String _truncateList(List<String> items, {int maxItems = 3}) {
    if (items.length <= maxItems) {
      return items.join(', ');
    }
    final displayed = items.take(maxItems).join(', ');
    return '$displayed, ... (共 ${items.length} 项)';
  }

  /// 上报验证指标
  void _reportMetrics(ConsistencyReport report) {
    // TODO(metrics): 集成监控系统上报
    // 可以上报到：
    // - Firebase Analytics
    // - 自定义监控平台
    // - Sentry (作为自定义事件)
    //
    // 指标示例:
    // - consistency_validation_result: success/failed/inconsistent
    // - consistency_validation_differences: 差异数量
    // - consistency_validation_duration_ms: 耗时
  }
}

// =============================================================================
// Provider
// =============================================================================

/// 一致性验证服务 Provider
///
/// 根据 ImConfig 配置创建验证服务
///
/// 使用方式：
/// ```dart
/// // 自动验证（根据采样率）
/// final service = ref.watch(consistencyValidationServiceProvider);
/// await service.validateIfNeeded();
///
/// // 强制验证（开发者工具）
/// await service.forceValidate();
/// ```
final consistencyValidationServiceProvider =
    Provider<ConsistencyValidationService>((ref) {
  final enabled = ref.watch(enableConsistencyValidationProvider);
  final sampleRate = ref.watch(consistencyValidationSampleRateProvider);
  final primaryMode = ref.watch(conversationListDataSourceModeProvider);

  return ConsistencyValidationService(
    enabled: enabled,
    sampleRate: sampleRate,
    primaryMode: primaryMode,
    createDataSource: (mode) => _createDataSourceForMode(ref, mode),
  );
});

/// 为指定模式创建数据源
///
/// 注意：此函数直接创建数据源实例，不通过 Provider
/// 用于一致性验证时临时创建不同模式的数据源
ConversationListDataSource _createDataSourceForMode(Ref ref, DataSourceMode mode) {
  switch (mode) {
    case DataSourceMode.xmpp:
      final conversationRepository = ref.read(conversationRepositoryProvider);
      final vCardsDao = ref.read(vCardsDaoProvider);
      final groupsDao = ref.read(groupsDaoProvider);

      return XmppConversationListSource(
        conversationRepository: conversationRepository,
        vCardsDao: vCardsDao,
        groupsDao: groupsDao,
      );

    case DataSourceMode.hybridClassId:
      final conversationRepository = ref.read(conversationRepositoryProvider);
      final contactRepository = ref.read(contactRepositoryProvider);
      final groupsDao = ref.read(groupsDaoProvider);
      final currentUserUid = ref.read(imUserIdProvider);

      dynamic imUserInfoService;
      try {
        imUserInfoService = ref.read(imUserInfoServiceProvider);
      } catch (e) {
        imUserInfoService = null;
      }

      return HybridConversationListSource(
        conversationRepository: conversationRepository,
        contactRepository: contactRepository,
        groupsDao: groupsDao,
        imUserInfoService: imUserInfoService,
        currentUserUid: currentUserUid,
      );

    case DataSourceMode.apiIncremental:
      final apiDatasource = ref.read(conversationApiDatasourceProvider);
      final conversationRepository = ref.read(conversationRepositoryProvider);
      final apiGroupSyncService = ref.read(apiGroupSyncServiceProvider);
      final apiGroupsDao = ref.read(apiGroupsDaoRequiredProvider);
      final apiUsersDao = ref.read(apiUsersDaoProvider);
      final vCardsDao = ref.read(vCardsDaoProvider);

      return ApiConversationListSource(
        conversationApiDatasource: apiDatasource,
        conversationRepository: conversationRepository,
        apiGroupSyncService: apiGroupSyncService,
        apiGroupsDao: apiGroupsDao,
        apiUsersDao: apiUsersDao,
        vCardsDao: vCardsDao,
      );
  }
}
