/// 错误代码枚举表
///
/// 功能职责：
/// - 统一管理所有错误代码
/// - 提供错误代码分类和描述
/// - 防止错误代码重复
/// - 便于错误代码维护

/// 客户端底层框架错误代码 (20XXX)
class FrameworkErrorCodes {
  /// 数据库操作失败 - 数据库连接或操作失败
  static const int database = 20001;

  /// 数据库连接失败 - 无法连接到数据库
  static const int databaseConnection = 20002;

  /// 数据库查询失败 - SQL查询执行失败
  static const int databaseQuery = 20003;

  /// 数据库事务失败 - 数据库事务回滚
  static const int databaseTransaction = 20004;

  /// 数据库约束违反 - 违反数据库约束
  static const int databaseConstraint = 20005;

  /// 文件系统操作失败 - 文件系统操作失败
  static const int fileSystem = 20006;

  /// 文件不存在 - 指定文件不存在
  static const int fileNotFound = 20007;

  /// 文件权限不足 - 没有文件访问权限
  static const int filePermission = 20008;

  /// 文件已存在 - 文件已存在无法创建
  static const int fileExists = 20009;

  /// 文件损坏 - 文件内容损坏
  static const int fileCorrupted = 20010;

  /// 磁盘空间不足 - 存储空间不足
  static const int diskSpaceFull = 20011;

  /// 加密操作失败 - 加密/解密操作失败
  static const int crypto = 20012;

  /// 加密算法不支持 - 不支持的加密算法
  static const int cryptoUnsupported = 20013;

  /// 密钥无效 - 加密密钥无效
  static const int cryptoInvalidKey = 20014;

  /// 签名验证失败 - 数字签名验证失败
  static const int cryptoSignatureInvalid = 20015;

  /// 图像处理失败 - 图像处理操作失败
  static const int image = 20016;

  /// 图像格式不支持 - 不支持的图像格式
  static const int imageUnsupportedFormat = 20017;

  /// 图像损坏 - 图像文件损坏
  static const int imageCorrupted = 20018;

  /// 图像尺寸过大 - 图像尺寸超出限制
  static const int imageTooLarge = 20019;

  /// 图像处理超时 - 图像处理超时
  static const int imageProcessingTimeout = 20020;

  /// 存储操作失败 - 本地存储操作失败
  static const int storage = 20021;

  /// 存储空间不足 - 本地存储空间不足
  static const int storageSpaceFull = 20022;

  /// 存储权限不足 - 没有存储访问权限
  static const int storagePermission = 20023;

  /// 存储设备不可用 - 存储设备不可用
  static const int storageUnavailable = 20024;

  /// 权限不足 - 应用权限不足
  static const int permission = 20025;

  /// 相机权限不足 - 没有相机访问权限
  static const int permissionCamera = 20026;

  /// 存储权限不足 - 没有存储访问权限
  static const int permissionStorage = 20027;

  /// 网络权限不足 - 没有网络访问权限
  static const int permissionNetwork = 20028;

  /// 位置权限不足 - 没有位置访问权限
  static const int permissionLocation = 20029;

  /// 麦克风权限不足 - 没有麦克风访问权限
  static const int permissionMicrophone = 20030;

  /// 配置错误 - 应用配置错误
  static const int configuration = 20031;

  /// 配置文件损坏 - 配置文件格式错误
  static const int configurationCorrupted = 20032;

  /// 配置项缺失 - 必需的配置项缺失
  static const int configurationMissing = 20033;

  /// 配置值无效 - 配置值格式或范围无效
  static const int configurationInvalid = 20034;

  /// 内存不足 - 系统内存不足
  static const int memoryInsufficient = 20035;

  /// 内存泄漏 - 检测到内存泄漏
  static const int memoryLeak = 20036;

  /// 线程异常 - 线程执行异常
  static const int threadException = 20037;

  /// 死锁检测 - 检测到死锁
  static const int deadlockDetected = 20038;

  /// 资源泄漏 - 系统资源泄漏
  static const int resourceLeak = 20039;

  /// 系统调用失败 - 底层系统调用失败
  static const int systemCallFailed = 20040;
}

/// 客户端业务错误代码 (30XXX-59XXX)
class BusinessErrorCodes {
  /// 认证相关错误 (30XXX)
  /// 用户名或密码错误 - 登录凭据无效
  static const int authInvalidCredentials = 30001;

  /// 登录已过期 - 用户会话已过期
  static const int authTokenExpired = 30002;

  /// 登录令牌无效 - 访问令牌格式错误或已失效
  static const int authTokenInvalid = 30003;

  /// 账户已被锁定 - 账户因安全原因被锁定
  static const int authAccountLocked = 30004;

  /// 账户已被禁用 - 账户已被管理员禁用
  static const int authAccountDisabled = 30005;

  /// 权限不足 - 用户权限不足以执行此操作
  static const int authInsufficientPermissions = 30006;

  /// 会话已过期 - 用户会话超时
  static const int authSessionExpired = 30007;

  /// 多设备登录冲突 - 账户在其他设备登录
  static const int authMultiDeviceConflict = 30008;

  /// 登录频率过高 - 登录尝试次数过多
  static const int authLoginRateLimit = 30009;

  /// 密码强度不足 - 密码不符合安全要求
  static const int authPasswordWeak = 30010;

  /// 验证码错误 - 验证码输入错误
  static const int authVerificationCodeInvalid = 30011;

  /// 验证码已过期 - 验证码已过期
  static const int authVerificationCodeExpired = 30012;

  /// 账户未激活 - 账户尚未激活
  static const int authAccountNotActivated = 30013;

  /// 登录方式不支持 - 不支持的登录方式
  static const int authLoginMethodUnsupported = 30014;

  /// 旧密码为空 - 未输入旧密码
  static const int authOldPasswordEmpty = 30015;

  /// 新密码为空 - 未输入新密码
  static const int authNewPasswordEmpty = 30016;

  /// 新密码与旧密码相同 - 新密码不能与旧密码相同
  static const int authPasswordSameAsOld = 30017;

  /// 密码过短 - 密码长度不足
  static const int authPasswordTooShort = 30018;

  /// 密码过长 - 密码长度超出限制
  static const int authPasswordTooLong = 30019;

  /// 密码缺少数字 - 密码必须包含数字
  static const int authPasswordNeedNumber = 30020;

  /// 密码缺少字母 - 密码必须包含字母
  static const int authPasswordNeedLetter = 30021;

  /// 密码缺少特殊字符 - 密码必须包含特殊字符
  static const int authPasswordNeedSpecial = 30022;

  // =================================================================
  // 以下业务错误代码已注释，应使用 API 返回的错误消息
  // 如需要，可按需取消注释
  // =================================================================

  // /// 用户相关错误 (31XXX)
  // /// 用户不存在 - 指定的用户不存在
  // static const int userNotFound = 31001;
  // /// 用户已存在 - 用户已存在无法创建
  // static const int userAlreadyExists = 31002;
  // /// 用户资料不完整 - 用户资料信息不完整
  // static const int userProfileIncomplete = 31003;
  // /// 密码强度不足 - 用户密码强度不符合要求
  // static const int userPasswordWeak = 31004;
  // /// 用户状态异常 - 用户状态异常无法操作
  // static const int userStatusAbnormal = 31005;
  // /// 用户权限不足 - 用户权限不足以执行操作
  // static const int userPermissionDenied = 31006;
  // /// 用户操作频率过高 - 用户操作过于频繁
  // static const int userOperationRateLimit = 31007;

  // /// 课程相关错误 (32XXX)
  // /// 课程不存在 - 指定的课程不存在
  // static const int courseNotFound = 32001;
  // /// 课程不可用 - 课程暂时不可用
  // static const int courseNotAvailable = 32002;
  // /// 课程访问被拒绝 - 没有课程访问权限
  // static const int courseAccessDenied = 32003;
  // /// 课程已报名 - 用户已报名该课程
  // static const int courseAlreadyEnrolled = 32004;
  // /// 课程已满员 - 课程报名人数已满
  // static const int courseFull = 32005;
  // /// 课程已结束 - 课程已结束无法报名
  // static const int courseEnded = 32006;
  // /// 课程时间冲突 - 课程时间与其他课程冲突
  // static const int courseTimeConflict = 32007;

  // /// 作业相关错误 (33XXX)
  // /// 作业不存在 - 指定的作业不存在
  // static const int assignmentNotFound = 33001;
  // /// 作业未提交 - 作业尚未提交
  // static const int assignmentNotSubmitted = 33002;
  // /// 作业截止时间已过 - 作业提交时间已过
  // static const int assignmentDeadlinePassed = 33003;
  // /// 作业已提交 - 作业已经提交
  // static const int assignmentAlreadySubmitted = 33004;
  // /// 作业格式错误 - 作业文件格式不正确
  // static const int assignmentFormatError = 33005;
  // /// 作业文件过大 - 作业文件大小超出限制
  // static const int assignmentFileTooLarge = 33006;
  // /// 作业评分中 - 作业正在评分中
  // static const int assignmentGrading = 33007;

  // /// 消息相关错误 (34XXX)
  // /// 消息不存在 - 指定的消息不存在
  // static const int messageNotFound = 34001;
  // /// 消息发送失败 - 消息发送失败
  // static const int messageSendFailed = 34002;
  // /// 消息接收者不存在 - 消息接收者不存在
  // static const int messageRecipientNotFound = 34003;
  // /// 消息内容违规 - 消息内容违反规定
  // static const int messageContentViolation = 34004;
  // /// 消息发送频率过高 - 消息发送过于频繁
  // static const int messageSendRateLimit = 34005;
  // /// 消息已删除 - 消息已被删除
  // static const int messageDeleted = 34006;

  // /// 日程相关错误 (35XXX)
  // /// 日程不存在 - 指定的日程不存在
  // static const int scheduleNotFound = 35001;
  // /// 日程时间冲突 - 日程时间与其他日程冲突
  // static const int scheduleConflict = 35002;
  // /// 日程时间无效 - 日程时间格式或范围无效
  // static const int scheduleInvalidTime = 35003;
  // /// 日程已过期 - 日程时间已过期
  // static const int scheduleExpired = 35004;
  // /// 日程权限不足 - 没有日程操作权限
  // static const int schedulePermissionDenied = 35005;

  // /// 工作台相关错误 (36XXX)
  // /// 工作台不存在 - 指定的工作台不存在
  // static const int workspaceNotFound = 36001;
  // /// 工作台访问被拒绝 - 没有工作台访问权限
  // static const int workspaceAccessDenied = 36002;
  // /// 工作台资源不存在 - 工作台资源不存在
  // static const int workspaceResourceNotFound = 36003;
  // /// 工作台空间不足 - 工作台存储空间不足
  // static const int workspaceSpaceInsufficient = 36004;
  // /// 工作台成员已满 - 工作台成员数量已满
  // static const int workspaceMemberFull = 36005;

  /// IM相关错误 (37XXX)
  /// XMPP未连接 - XMPP连接未建立
  static const int imNotConnected = 37001;

  /// JID格式错误 - Jabber ID格式不正确
  static const int imInvalidJid = 37002;

  /// XMPP密码错误 - XMPP认证密码无效
  static const int imInvalidPassword = 37003;

  /// 消息内容为空 - 消息内容不能为空
  static const int imEmptyMessage = 37004;

  /// 消息内容过长 - 消息内容超过最大长度
  static const int imMessageTooLong = 37005;

  /// 接收者JID无效 - 接收者JID格式错误或不存在
  static const int imInvalidRecipient = 37006;

  /// 在线状态无效 - 在线状态类型不正确
  static const int imInvalidPresence = 37007;

  /// 通用业务错误 (39XXX)
  /// 数据验证失败 - 输入数据验证失败
  static const int validationFailed = 39001;

  /// 业务规则违反 - 违反业务规则
  static const int businessRuleViolation = 39002;

  /// 资源不存在 - 请求的资源不存在
  static const int resourceNotFound = 39003;

  /// 资源冲突 - 资源状态冲突
  static const int resourceConflict = 39004;

  /// 操作不被允许 - 当前操作不被允许
  static const int operationNotAllowed = 39005;

  /// 配额超出限制 - 使用配额超出限制
  static const int quotaExceeded = 39006;

  /// 数据格式错误 - 数据格式不正确
  static const int dataFormatError = 39007;

  /// 数据完整性错误 - 数据完整性检查失败
  static const int dataIntegrityError = 39008;

  /// 操作超时 - 操作执行超时
  static const int operationTimeout = 39009;

  /// 并发冲突 - 并发操作冲突
  static const int concurrencyConflict = 39010;
}
