/// Gender enumeration
///
/// 性别：0=unknown, 1=male, 2=female
enum Gender {
  unknown(0),
  male(1),
  female(2);

  const Gender(this.value);
  final int value;

  /// 从 int 创建
  static Gender fromInt(int? value) {
    if (value == null) return Gender.unknown;
    return Gender.values.firstWhere(
      (e) => e.value == value,
      orElse: () => Gender.unknown,
    );
  }

  /// 从 String 创建
  ///
  /// 支持格式：
  /// - 数字字符串："0", "1", "2"
  /// - 名称字符串："male", "female", "unknown"
  static Gender fromString(String? value) {
    if (value == null || value.isEmpty) return Gender.unknown;

    // 尝试解析为数字
    final intValue = int.tryParse(value);
    if (intValue != null) {
      return fromInt(intValue);
    }

    // 尝试按名称匹配
    final lowerValue = value.toLowerCase();
    return Gender.values.firstWhere(
      (e) => e.name.toLowerCase() == lowerValue,
      orElse: () => Gender.unknown,
    );
  }
}
