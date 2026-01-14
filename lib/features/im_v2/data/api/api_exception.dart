/// API 异常
///
/// 用于 API 调用过程中的错误处理
class ApiException implements Exception {
  const ApiException({
    required this.code,
    required this.message,
    this.details,
  });

  /// 错误码
  ///
  /// - 0: 成功
  /// - 负数: 网络/系统错误
  /// - 正数: 业务错误
  final int code;

  /// 错误信息
  final String message;

  /// 错误详情（可选）
  final dynamic details;

  @override
  String toString() => 'ApiException(code: $code, message: $message)';

  /// 是否为网络错误
  bool get isNetworkError => code < 0;

  /// 是否为业务错误
  bool get isBusinessError => code > 0;
}
