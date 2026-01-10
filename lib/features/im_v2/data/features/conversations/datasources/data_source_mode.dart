/// 会话列表数据源模式
///
/// 支持三种数据源模式，用于社群改造的数据一致性验证：
/// - xmpp: 纯 XMPP（完全基于 Bookmarks）
/// - hybridClassId: classId + XMPP（当前实现，班级群通过 API 获取成员）
/// - apiIncremental: 全 API 增量混合（API 提供初始列表，XMPP 提供实时更新）
///
/// 设计目标：
/// - 运行时可切换数据源
/// - 支持多数据源一致性验证
/// - 渐进式迁移到全 API 模式
enum DataSourceMode {
  /// 模式 1: 纯 XMPP
  ///
  /// 数据来源：
  /// - 会话列表：XMPP Bookmarks
  /// - 群成员：XMPP Presence/Disco
  /// - 用户信息：VCards 表
  ///
  /// 适用场景：
  /// - XMPP 基础功能验证
  /// - 业务 API 不可用时的降级方案
  xmpp('xmpp', '纯 XMPP', '完全基于 XMPP Bookmarks'),

  /// 模式 2: classId + XMPP（当前默认）
  ///
  /// 数据来源：
  /// - 会话列表：XMPP Bookmarks
  /// - 班级群成员：API /api/classes/{classId}/members
  /// - 用户信息：ApiUsers + VCards
  ///
  /// 适用场景：
  /// - 当前生产环境
  /// - 班级群成员信息需要业务数据
  hybridClassId('hybrid', 'ClassId + XMPP', '班级群通过 API 获取成员'),

  /// 模式 3: 全 API 增量混合
  ///
  /// 数据来源：
  /// - 初始列表：GET /api/v2/im/conversations
  /// - 群成员：GET /api/v2/im/conversations/:id/members
  /// - 实时更新：XMPP 消息/Presence
  /// - 新群发现：XMPP → by-jid API 补充
  ///
  /// 适用场景：
  /// - 社群改造后的目标模式
  /// - 支持更丰富的业务字段（社区、权限等）
  apiIncremental('api', '全 API 增量', 'API 初始列表 + XMPP 实时更新');

  /// 存储/序列化用的 key
  final String key;

  /// 用户可见的显示名称
  final String displayName;

  /// 描述说明
  final String description;

  const DataSourceMode(this.key, this.displayName, this.description);

  /// 从存储字符串解析
  static DataSourceMode fromKey(String key) {
    return DataSourceMode.values.firstWhere(
      (m) => m.key == key.toLowerCase(),
      orElse: () => DataSourceMode.hybridClassId, // 默认混合模式
    );
  }
}

/// DataSourceMode 扩展方法
extension DataSourceModeExtension on DataSourceMode {
  /// 是否使用业务 API
  bool get usesBusinessApi {
    switch (this) {
      case DataSourceMode.xmpp:
        return false;
      case DataSourceMode.hybridClassId:
      case DataSourceMode.apiIncremental:
        return true;
    }
  }

  /// 是否需要 XMPP 连接
  bool get requiresXmpp {
    // 所有模式都需要 XMPP 连接（至少用于实时消息）
    return true;
  }
}
