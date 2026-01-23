/// 会话列表数据源模式
///
/// 支持两种数据源模式：
/// - hybridClassId: classId + XMPP（当前 staging/prod 环境）
/// - apiIncremental: 全 API 增量混合（dev 环境，目标模式）
///
/// 设计目标：
/// - 运行时可切换数据源
/// - 渐进式迁移到全 API 模式
enum DataSourceMode {
  /// 模式 1: classId + XMPP（当前默认）
  ///
  /// 数据来源：
  /// - 会话列表：XMPP Bookmarks
  /// - 班级群成员：API /api/classes/{classId}/members
  /// - 用户信息：ApiUsers 表
  ///
  /// 适用场景：
  /// - staging/prod 环境
  /// - 班级群成员信息需要业务数据
  hybridClassId('hybrid', 'ClassId + XMPP', '班级群通过 API 获取成员'),

  /// 模式 2: 全 API 增量混合
  ///
  /// 数据来源：
  /// - 初始列表：GET /api/v2/im/conversations
  /// - 群成员：GET /api/v2/im/conversations/:id/members
  /// - 实时更新：XMPP 消息/Presence
  /// - 新群发现：XMPP → by-jid API 补充
  ///
  /// 适用场景：
  /// - dev 环境（目标模式）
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
      orElse: () => DataSourceMode.apiIncremental, // 默认全 API 增量模式
    );
  }
}

/// DataSourceMode 扩展方法
extension DataSourceModeExtension on DataSourceMode {
  /// 是否使用业务 API（所有模式都使用）
  bool get usesBusinessApi => true;

  /// 是否需要 XMPP 连接（所有模式都需要，用于实时消息）
  bool get requiresXmpp => true;
}
