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
}
