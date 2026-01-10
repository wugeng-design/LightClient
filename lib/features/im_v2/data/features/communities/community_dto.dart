/// 社区数据传输对象
///
/// 用于数据源层与业务层之间的数据传输
/// 来自 API GET /api/v2/im/conversations 的 communityList 字段
///
/// API 响应字段映射：
/// - id: 社区ID
/// - name: 社区名称
/// - type: 社区类型 (1-培训社区 2-合作社区 3-员工社区)
/// - typeName: 社区类型名称
class CommunityDto {
  const CommunityDto({
    required this.id,
    required this.name,
    required this.type,
    this.typeName,
  });

  /// 社区ID
  final int id;

  /// 社区名称
  final String name;

  /// 社区类型
  /// - 1: 培训社区
  /// - 2: 合作社区
  /// - 3: 员工社区
  final int type;

  /// 社区类型名称（API 下发）
  final String? typeName;

  // ===========================================================================
  // 便捷属性
  // ===========================================================================

  /// 生成头像文字（取名字前1-2个字符）
  ///
  /// 规则：
  /// - 如果名称长度 > 2，取前2个字符
  /// - 否则取完整名称
  String get avatarText {
    if (name.isEmpty) return '';
    return name.length > 2 ? name.substring(0, 2) : name;
  }

  /// 社区类型显示名称
  String get typeDisplayName {
    if (typeName != null && typeName!.isNotEmpty) {
      return typeName!;
    }
    return CommunityType.fromValue(type).displayName;
  }

  /// 是否为培训社区
  bool get isTrainingCommunity => type == CommunityType.training.value;

  /// 是否为合作社区
  bool get isCooperationCommunity => type == CommunityType.cooperation.value;

  /// 是否为员工社区
  bool get isEmployeeCommunity => type == CommunityType.employee.value;

  // ===========================================================================
  // 工厂方法
  // ===========================================================================

  /// 从 API JSON 创建
  factory CommunityDto.fromJson(Map<String, dynamic> json) {
    return CommunityDto(
      id: json['id'] as int,
      name: json['name'] as String? ?? '',
      type: json['type'] as int? ?? 1,
      typeName: json['typeName'] as String?,
    );
  }

  /// 转换为 JSON（用于调试）
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'type': type,
      'typeName': typeName,
    };
  }

  /// 复制并修改部分字段
  CommunityDto copyWith({
    int? id,
    String? name,
    int? type,
    String? typeName,
  }) {
    return CommunityDto(
      id: id ?? this.id,
      name: name ?? this.name,
      type: type ?? this.type,
      typeName: typeName ?? this.typeName,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CommunityDto &&
          runtimeType == other.runtimeType &&
          id == other.id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() => 'CommunityDto(id: $id, name: $name, type: $type)';
}

// =============================================================================
// 枚举定义
// =============================================================================

/// 社区类型
enum CommunityType {
  /// 培训社区
  training(1),

  /// 合作社区
  cooperation(2),

  /// 员工社区
  employee(3);

  const CommunityType(this.value);
  final int value;

  static CommunityType fromValue(int value) {
    return CommunityType.values.firstWhere(
      (e) => e.value == value,
      orElse: () => CommunityType.training,
    );
  }

  String get displayName {
    switch (this) {
      case CommunityType.training:
        return '培训社区';
      case CommunityType.cooperation:
        return '合作社区';
      case CommunityType.employee:
        return '员工社区';
    }
  }
}
