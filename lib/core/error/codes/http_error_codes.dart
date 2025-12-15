/// HTTP状态码映射工具类
///
/// 职责：
/// - 将HTTP状态码映射到错误代码
/// - 通过ErrorMessages获取错误消息
///
/// 网络错误代码 (10XXX)
class NetworkErrorCodes {
  /// 网络连接失败 - 无法建立网络连接
  static const int connection = 10001;

  /// 连接超时 - 建立连接超时
  static const int connectionTimeout = 10002;

  /// 请求超时 - 发送请求超时
  static const int requestTimeout = 10003;

  /// 响应超时 - 等待响应超时
  static const int responseTimeout = 10004;

  /// DNS解析失败 - 域名解析失败
  static const int dns = 10005;

  /// SSL证书错误 - SSL/TLS证书验证失败
  static const int ssl = 10006;

  /// 证书过期 - SSL证书已过期
  static const int sslExpired = 10007;

  /// 证书不受信任 - SSL证书不受信任
  static const int sslUntrusted = 10008;

  /// 无网络连接 - 设备无网络连接
  static const int noNetwork = 10009;

  /// 网络不可用 - 网络服务不可用
  static const int networkUnavailable = 10010;

  /// 服务器错误 - 服务器返回错误
  static const int server = 10011;

  /// 服务器内部错误 - 500错误
  static const int serverInternal = 10012;

  /// 服务器维护中 - 503错误
  static const int serverMaintenance = 10013;

  /// 网关错误 - 502错误
  static const int gateway = 10014;

  /// 网关超时 - 504错误
  static const int gatewayTimeout = 10015;

  /// 服务不可用 - 服务暂时不可用
  static const int serviceUnavailable = 10016;

  /// 请求被拒绝 - 服务器拒绝请求
  static const int requestRejected = 10017;

  /// 请求已取消 - 用户或系统取消请求
  static const int requestCancelled = 10018;

  /// 请求频率过高 - 429错误
  static const int rateLimitExceeded = 10019;

  /// 请求参数错误 - 400错误
  static const int badRequest = 10020;

  /// 认证失败 - 401错误
  static const int unauthorized = 10021;

  /// 权限不足 - 403错误
  static const int forbidden = 10022;

  /// 资源不存在 - 404错误
  static const int notFound = 10023;

  /// 请求冲突 - 409错误
  static const int conflict = 10024;

  /// 请求实体过大 - 413错误
  static const int payloadTooLarge = 10025;

  /// 请求头过大 - 431错误
  static const int headerTooLarge = 10026;

  /// 不支持的媒体类型 - 415错误
  static const int unsupportedMediaType = 10027;

  /// 请求范围不可满足 - 416错误
  static const int rangeNotSatisfiable = 10028;

  /// 期望失败 - 417错误
  static const int expectationFailed = 10029;

  /// 请求实体格式错误 - 422错误
  static const int unprocessableEntity = 10030;

  /// 请求被锁定 - 423错误
  static const int locked = 10031;

  /// 请求失败依赖 - 424错误
  static const int failedDependency = 10032;

  /// 需要升级 - 426错误
  static const int upgradeRequired = 10033;

  /// 需要先决条件 - 428错误
  static const int preconditionRequired = 10034;

  /// 请求头字段过大 - 431错误
  static const int requestHeaderFieldsTooLarge = 10035;

  /// 由于法律原因不可用 - 451错误
  static const int unavailableForLegalReasons = 10036;
}

/// 分类逻辑：
/// - HTTP 200 → 服务器业务错误
/// - 其他所有情况 → 网络错误
class HttpStatusMapping {
  /// HTTP状态码到错误代码的映射表
  static final Map<int, int> _statusCodeToErrorCode = {
    // 4xx 客户端错误
    400: NetworkErrorCodes.badRequest,
    401: NetworkErrorCodes.unauthorized,
    403: NetworkErrorCodes.forbidden,
    404: NetworkErrorCodes.notFound,
    409: NetworkErrorCodes.conflict,
    413: NetworkErrorCodes.payloadTooLarge,
    415: NetworkErrorCodes.unsupportedMediaType,
    416: NetworkErrorCodes.rangeNotSatisfiable,
    417: NetworkErrorCodes.expectationFailed,
    422: NetworkErrorCodes.unprocessableEntity,
    423: NetworkErrorCodes.locked,
    424: NetworkErrorCodes.failedDependency,
    426: NetworkErrorCodes.upgradeRequired,
    428: NetworkErrorCodes.preconditionRequired,
    429: NetworkErrorCodes.rateLimitExceeded,
    431: NetworkErrorCodes.requestHeaderFieldsTooLarge,
    451: NetworkErrorCodes.unavailableForLegalReasons,

    // 5xx 服务器错误
    500: NetworkErrorCodes.serverInternal,
    501: NetworkErrorCodes.server,
    502: NetworkErrorCodes.gateway,
    503: NetworkErrorCodes.serviceUnavailable,
    504: NetworkErrorCodes.gatewayTimeout,
    505: NetworkErrorCodes.server,
    506: NetworkErrorCodes.server,
    507: NetworkErrorCodes.server,
    508: NetworkErrorCodes.server,
    510: NetworkErrorCodes.server,
    511: NetworkErrorCodes.server,
  };

  /// 根据HTTP状态码获取错误代码
  static int getErrorCode(int statusCode) {
    return _statusCodeToErrorCode[statusCode] ?? NetworkErrorCodes.server;
  }

  /// 判断是否可以重试
  static bool canRetry(int statusCode) {
    if (statusCode >= 500 && statusCode < 600) {
      return statusCode != 501; // 501 不支持的功能不重试
    }
    // 429 频率限制可以重试
    if (statusCode == 429) {
      return true;
    }
    // 其他错误通常不重试
    return false;
  }
}
