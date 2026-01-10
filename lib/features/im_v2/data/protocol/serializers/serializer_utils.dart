/// 序列化器工具类
///
/// 提供序列化器共用的辅助方法
library;

/// 序列化器工具
class SerializerUtils {
  /// 生成唯一 ID
  static String generateId() {
    return DateTime.now().microsecondsSinceEpoch.toRadixString(36);
  }
}
