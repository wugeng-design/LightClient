/// 错误消息映射
///
/// 功能职责：
/// - 统一管理所有错误代码对应的错误消息
/// - 支持错误消息本地化
/// - 便于错误消息维护和更新

import 'client_error_codes.dart';
// server_error_codes.dart 已清空 - 服务器错误使用 API 返回的消息
import 'http_error_codes.dart';

/// 错误消息映射工具类
class ErrorMessages {
  /// 网络错误消息映射
  static const Map<int, String> _networkMessages = {
    NetworkErrorCodes.connection: '网络连接失败',
    NetworkErrorCodes.connectionTimeout: '连接超时',
    NetworkErrorCodes.requestTimeout: '请求超时',
    NetworkErrorCodes.responseTimeout: '响应超时',
    NetworkErrorCodes.dns: 'DNS解析失败',
    NetworkErrorCodes.ssl: 'SSL证书错误',
    NetworkErrorCodes.sslExpired: 'SSL证书已过期',
    NetworkErrorCodes.sslUntrusted: 'SSL证书不受信任',
    NetworkErrorCodes.noNetwork: '无网络连接',
    NetworkErrorCodes.networkUnavailable: '网络不可用',
    NetworkErrorCodes.server: '服务器错误',
    NetworkErrorCodes.serverInternal: '服务器内部错误',
    NetworkErrorCodes.serverMaintenance: '服务器维护中',
    NetworkErrorCodes.gateway: '网关错误',
    NetworkErrorCodes.gatewayTimeout: '网关超时',
    NetworkErrorCodes.serviceUnavailable: '服务不可用',
    NetworkErrorCodes.requestRejected: '请求被拒绝',
    NetworkErrorCodes.requestCancelled: '请求已取消',
    NetworkErrorCodes.rateLimitExceeded: '请求频率过高',
    NetworkErrorCodes.badRequest: '请求参数错误',
    NetworkErrorCodes.unauthorized: '认证失败',
    NetworkErrorCodes.forbidden: '权限不足',
    NetworkErrorCodes.notFound: '资源不存在',
    NetworkErrorCodes.conflict: '资源冲突',
    NetworkErrorCodes.payloadTooLarge: '请求实体过大',
    NetworkErrorCodes.headerTooLarge: '请求头过大',
    NetworkErrorCodes.unsupportedMediaType: '不支持的媒体类型',
    NetworkErrorCodes.rangeNotSatisfiable: '请求范围不可满足',
    NetworkErrorCodes.expectationFailed: '期望失败',
    NetworkErrorCodes.unprocessableEntity: '请求参数验证失败',
    NetworkErrorCodes.locked: '请求被锁定',
    NetworkErrorCodes.failedDependency: '请求失败依赖',
    NetworkErrorCodes.upgradeRequired: '需要升级',
    NetworkErrorCodes.preconditionRequired: '需要先决条件',
    NetworkErrorCodes.requestHeaderFieldsTooLarge: '请求头字段过大',
    NetworkErrorCodes.unavailableForLegalReasons: '由于法律原因不可用',
  };

  /// 框架错误消息映射
  static const Map<int, String> _frameworkMessages = {
    FrameworkErrorCodes.database: '数据库操作失败',
    FrameworkErrorCodes.databaseConnection: '数据库连接失败',
    FrameworkErrorCodes.databaseQuery: '数据库查询失败',
    FrameworkErrorCodes.databaseTransaction: '数据库事务失败',
    FrameworkErrorCodes.databaseConstraint: '数据库约束违反',
    FrameworkErrorCodes.fileSystem: '文件系统操作失败',
    FrameworkErrorCodes.fileNotFound: '文件不存在',
    FrameworkErrorCodes.filePermission: '文件权限不足',
    FrameworkErrorCodes.fileExists: '文件已存在',
    FrameworkErrorCodes.fileCorrupted: '文件损坏',
    FrameworkErrorCodes.diskSpaceFull: '磁盘空间不足',
    FrameworkErrorCodes.crypto: '加密操作失败',
    FrameworkErrorCodes.cryptoUnsupported: '加密算法不支持',
    FrameworkErrorCodes.cryptoInvalidKey: '密钥无效',
    FrameworkErrorCodes.cryptoSignatureInvalid: '签名验证失败',
    FrameworkErrorCodes.image: '图像处理失败',
    FrameworkErrorCodes.imageUnsupportedFormat: '图像格式不支持',
    FrameworkErrorCodes.imageCorrupted: '图像损坏',
    FrameworkErrorCodes.imageTooLarge: '图像尺寸过大',
    FrameworkErrorCodes.imageProcessingTimeout: '图像处理超时',
    FrameworkErrorCodes.storage: '存储操作失败',
    FrameworkErrorCodes.storageSpaceFull: '存储空间不足',
    FrameworkErrorCodes.storagePermission: '存储权限不足',
    FrameworkErrorCodes.storageUnavailable: '存储设备不可用',
    FrameworkErrorCodes.permission: '权限不足',
    FrameworkErrorCodes.permissionCamera: '相机权限不足',
    FrameworkErrorCodes.permissionStorage: '存储权限不足',
    FrameworkErrorCodes.permissionNetwork: '网络权限不足',
    FrameworkErrorCodes.permissionLocation: '位置权限不足',
    FrameworkErrorCodes.permissionMicrophone: '麦克风权限不足',
    FrameworkErrorCodes.configuration: '配置错误',
    FrameworkErrorCodes.configurationCorrupted: '配置文件损坏',
    FrameworkErrorCodes.configurationMissing: '配置项缺失',
    FrameworkErrorCodes.configurationInvalid: '配置值无效',
    FrameworkErrorCodes.memoryInsufficient: '内存不足',
    FrameworkErrorCodes.memoryLeak: '内存泄漏',
    FrameworkErrorCodes.threadException: '线程异常',
    FrameworkErrorCodes.deadlockDetected: '死锁检测',
    FrameworkErrorCodes.resourceLeak: '资源泄漏',
    FrameworkErrorCodes.systemCallFailed: '系统调用失败',
  };

  /// 业务错误消息映射
  static const Map<int, String> _businessMessages = {
    // 认证相关错误 (30XXX)
    BusinessErrorCodes.authInvalidCredentials: '用户名或密码错误',
    BusinessErrorCodes.authTokenExpired: '登录已过期，请重新登录',
    BusinessErrorCodes.authTokenInvalid: '登录令牌无效',
    BusinessErrorCodes.authAccountLocked: '账户已被锁定，请联系管理员',
    BusinessErrorCodes.authAccountDisabled: '账户已被禁用',
    BusinessErrorCodes.authInsufficientPermissions: '权限不足，无法执行此操作',
    BusinessErrorCodes.authSessionExpired: '会话已过期，请重新登录',
    BusinessErrorCodes.authMultiDeviceConflict: '多设备登录冲突',
    BusinessErrorCodes.authLoginRateLimit: '登录频率过高',
    BusinessErrorCodes.authPasswordWeak: '密码强度不足',
    BusinessErrorCodes.authVerificationCodeInvalid: '验证码错误',
    BusinessErrorCodes.authVerificationCodeExpired: '验证码已过期',
    BusinessErrorCodes.authAccountNotActivated: '账户未激活',
    BusinessErrorCodes.authLoginMethodUnsupported: '登录方式不支持',
    BusinessErrorCodes.authOldPasswordEmpty: '请输入旧密码',
    BusinessErrorCodes.authNewPasswordEmpty: '请输入新密码',
    BusinessErrorCodes.authPasswordSameAsOld: '新密码不能与旧密码相同',
    BusinessErrorCodes.authPasswordTooShort: '密码长度不足',
    BusinessErrorCodes.authPasswordTooLong: '密码长度超出限制',
    BusinessErrorCodes.authPasswordNeedNumber: '密码必须包含数字',
    BusinessErrorCodes.authPasswordNeedLetter: '密码必须包含字母',
    BusinessErrorCodes.authPasswordNeedSpecial: '密码必须包含特殊字符',

    // =================================================================
    // 以下业务错误已注释，应使用 API 返回的错误消息
    // =================================================================
    // 用户相关错误 (31XXX)
    // BusinessErrorCodes.userNotFound: '用户不存在',
    // BusinessErrorCodes.userAlreadyExists: '用户已存在',
    // BusinessErrorCodes.userProfileIncomplete: '用户资料不完整',
    // BusinessErrorCodes.userPasswordWeak: '密码强度不足',
    // BusinessErrorCodes.userStatusAbnormal: '用户状态异常',
    // BusinessErrorCodes.userPermissionDenied: '用户权限不足',
    // BusinessErrorCodes.userOperationRateLimit: '用户操作频率过高',

    // 课程相关错误 (32XXX)
    // BusinessErrorCodes.courseNotFound: '课程不存在',
    // BusinessErrorCodes.courseNotAvailable: '课程不可用',
    // BusinessErrorCodes.courseAccessDenied: '没有课程访问权限',
    // BusinessErrorCodes.courseAlreadyEnrolled: '已报名该课程',
    // BusinessErrorCodes.courseFull: '课程已满员',
    // BusinessErrorCodes.courseEnded: '课程已结束',
    // BusinessErrorCodes.courseTimeConflict: '课程时间冲突',

    // 作业相关错误 (33XXX)
    // BusinessErrorCodes.assignmentNotFound: '作业不存在',
    // BusinessErrorCodes.assignmentNotSubmitted: '作业未提交',
    // BusinessErrorCodes.assignmentDeadlinePassed: '作业提交时间已过',
    // BusinessErrorCodes.assignmentAlreadySubmitted: '作业已提交',
    // BusinessErrorCodes.assignmentFormatError: '作业格式错误',
    // BusinessErrorCodes.assignmentFileTooLarge: '作业文件过大',
    // BusinessErrorCodes.assignmentGrading: '作业评分中',

    // 消息相关错误 (34XXX)
    // BusinessErrorCodes.messageNotFound: '消息不存在',
    // BusinessErrorCodes.messageSendFailed: '消息发送失败',
    // BusinessErrorCodes.messageRecipientNotFound: '消息接收者不存在',
    // BusinessErrorCodes.messageContentViolation: '消息内容违规',
    // BusinessErrorCodes.messageSendRateLimit: '消息发送频率过高',
    // BusinessErrorCodes.messageDeleted: '消息已被删除',

    // 日程相关错误 (35XXX)
    // BusinessErrorCodes.scheduleNotFound: '日程不存在',
    // BusinessErrorCodes.scheduleConflict: '日程时间冲突',
    // BusinessErrorCodes.scheduleInvalidTime: '日程时间无效',
    // BusinessErrorCodes.scheduleExpired: '日程已过期',
    // BusinessErrorCodes.schedulePermissionDenied: '日程权限不足',

    // 工作台相关错误 (36XXX)
    // BusinessErrorCodes.workspaceNotFound: '工作台不存在',
    // BusinessErrorCodes.workspaceAccessDenied: '没有工作台访问权限',
    // BusinessErrorCodes.workspaceResourceNotFound: '工作台资源不存在',
    // BusinessErrorCodes.workspaceSpaceInsufficient: '工作台空间不足',
    // BusinessErrorCodes.workspaceMemberFull: '工作台成员已满',

    // IM相关错误 (37XXX)
    BusinessErrorCodes.imNotConnected: 'XMPP未连接',
    BusinessErrorCodes.imInvalidJid: 'JID格式错误',
    BusinessErrorCodes.imInvalidPassword: 'XMPP密码错误',
    BusinessErrorCodes.imEmptyMessage: '消息内容为空',
    BusinessErrorCodes.imMessageTooLong: '消息内容过长',
    BusinessErrorCodes.imInvalidRecipient: '接收者JID无效',
    BusinessErrorCodes.imInvalidPresence: '在线状态无效',

    // 通用业务错误 (39XXX)
    BusinessErrorCodes.validationFailed: '数据验证失败',
    BusinessErrorCodes.businessRuleViolation: '违反业务规则',
    BusinessErrorCodes.resourceNotFound: '资源不存在',
    BusinessErrorCodes.resourceConflict: '资源冲突',
    BusinessErrorCodes.operationNotAllowed: '操作不被允许',
    BusinessErrorCodes.quotaExceeded: '配额超出限制',
    BusinessErrorCodes.dataFormatError: '数据格式错误',
    BusinessErrorCodes.dataIntegrityError: '数据完整性错误',
    BusinessErrorCodes.operationTimeout: '操作超时',
    BusinessErrorCodes.concurrencyConflict: '并发冲突',
  };

  // =================================================================
  // 服务器错误消息映射已移除
  // 服务器错误 (60XXX-99XXX) 应使用 API 返回的 message
  // =================================================================

  /// 根据错误代码获取错误消息
  static String getMessage(int code) {
    // 网络错误 (10XXX)
    if (code >= 10001 && code <= 19999) {
      return _networkMessages[code] ?? '网络错误';
    }

    // 框架错误 (20XXX)
    if (code >= 20001 && code <= 29999) {
      return _frameworkMessages[code] ?? '框架错误';
    }

    // 业务错误 (30XXX-59XXX)
    if (code >= 30001 && code <= 59999) {
      return _businessMessages[code] ?? '业务错误';
    }

    // 服务器错误 (60XXX-99XXX)
    // 注意: 服务器错误应使用 ApiResponse.msg 字段
    // 此方法仅作为 fallback，实际应在 Repository 层使用 response.msg
    if (code >= 60001 && code <= 99999) {
      return '服务器错误'; // 应使用 ApiResponse.msg
    }
    return '未知错误';
  }
}
