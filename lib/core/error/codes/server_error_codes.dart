/// 服务器错误代码定义
///
/// 与服务器错误码保持同步，用于客户端特殊处理逻辑
/// 错误消息应使用 API 下发的内容，此处仅作为错误码常量定义

// =============================================================================
// 公共错误码 600000 ~ 600999
// =============================================================================

/// 公共错误码
class ServerCommonErrorCodes {
  static const int success = 0;
  static const int serverError = 600000;        // 服务器内部错误
  static const int authFailed = 600001;         // 认证失败
  static const int notFound = 600002;           // 资源未找到
  static const int panic = 600003;              // 系统开小差了
  static const int tokenInvalid = 600004;       // Token无效
  static const int forbidden = 600005;          // 未授权
  static const int tooManyRequests = 600006;    // 请求过多
  static const int paramsError = 600007;        // 参数错误
  static const int verificationCode = 600008;   // 验证码错误或过期
  static const int fileUpload = 600009;         // 文件上传失败
  static const int refreshTokenInvalid = 600010; // RefreshToken无效
}

// =============================================================================
// 用户模块错误码 601000 ~ 601999
// =============================================================================

/// 用户模块错误码
class ServerUserErrorCodes {
  static const int userInvalid = 601001;        // 用户异常
  static const int userNameOccupied = 601002;   // 用户名已被占用
  static const int userNotRight = 601003;       // 用户名或密码不正确
  static const int userNotActive = 601004;      // 用户未激活
  static const int userPassNotRight = 601005;   // 用户密码不正确
}

// =============================================================================
// 班级模块错误码 602000 ~ 602999
// =============================================================================

/// 班级模块错误码
class ServerClassErrorCodes {
  static const int classNotExist = 602001;      // 班级不存在
  static const int userNotInClass = 602002;     // 用户不属于此班级
}

// =============================================================================
// 课程模块错误码 603000 ~ 603999
// =============================================================================

/// 课程模块错误码
class ServerCourseErrorCodes {
  static const int courseNotExist = 603001;     // 课程不存在
  static const int courseNotInClass = 603002;   // 课程不属于此班级
}

// =============================================================================
// 认证特殊处理逻辑
// =============================================================================

/// 服务器认证相关错误码（需要客户端特殊处理）
class ServerAuthErrorCodes {
  /// Access Token 过期或无效，需要刷新 token
  ///
  /// 处理方式：调用 refreshToken API 获取新 token
  static const int tokenExpired = ServerCommonErrorCodes.tokenInvalid; // 600004

  /// Refresh Token 过期或无效，需要重新登录
  ///
  /// 处理方式：清除本地会话，跳转到登录页
  static const int refreshTokenInvalid = ServerCommonErrorCodes.refreshTokenInvalid; // 600010

  /// 判断是否需要刷新 token
  static bool needsTokenRefresh(int code) => code == tokenExpired;

  /// 判断是否需要重新登录
  static bool needsReLogin(int code) => code == refreshTokenInvalid;
}

// =============================================================================
// 服务器错误码消息映射
// =============================================================================

/// 服务器错误码消息映射
///
/// 某些服务器错误码的 msg 不够友好，需要客户端映射为用户可理解的消息
class ServerErrorMessages {
  /// 错误码到用户友好消息的映射
  static const Map<int, String> _messages = {
    // 用户模块
    ServerUserErrorCodes.userInvalid: '用户不存在',
    ServerUserErrorCodes.userNotRight: '用户名或密码不正确',
    ServerUserErrorCodes.userNotActive: '用户未激活',
    ServerUserErrorCodes.userPassNotRight: '密码不正确',
  };

  /// 获取用户友好的错误消息
  ///
  /// [code] 服务器错误码
  /// [serverMsg] 服务器返回的原始消息
  /// [defaultMsg] 默认消息（当无映射且服务器消息为空时使用）
  ///
  /// 优先级：映射消息 > 服务器消息 > 默认消息
  static String getMessage(int code, String serverMsg, [String defaultMsg = '操作失败']) {
    // 优先使用映射的消息
    if (_messages.containsKey(code)) {
      return _messages[code]!;
    }

    // 其次使用服务器返回的消息
    if (serverMsg.isNotEmpty) {
      return serverMsg;
    }

    // 最后使用默认消息
    return defaultMsg;
  }
}
