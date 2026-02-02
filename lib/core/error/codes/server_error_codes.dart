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
  static const int serverError = 600000;         // 服务器内部错误
  static const int authFailed = 600001;          // 认证失败
  static const int notFound = 600002;            // 资源未找到
  static const int panic = 600003;               // 系统开小差了
  static const int tokenInvalid = 600004;        // Token无效
  static const int forbidden = 600005;           // 未授权
  static const int tooManyRequests = 600006;     // 请求过多
  static const int paramsError = 600007;         // 参数错误
  static const int verificationCode = 600008;    // 验证码错误或过期
  static const int fileUpload = 600009;          // 文件上传失败
  static const int refreshTokenInvalid = 600010; // RefreshToken无效
  static const int coverData = 600011;           // 数据转换错误
}

// =============================================================================
// 用户模块错误码 601000 ~ 601999
// =============================================================================

/// 用户模块错误码
class ServerUserErrorCodes {
  // 用户相关 601001-601099
  static const int userInvalid = 601001;         // 用户异常
  static const int userNameOccupied = 601002;    // 用户名已被占用
  static const int userNotRight = 601003;        // 用户名或密码不正确
  static const int userNotActive = 601004;       // 用户未激活
  static const int userPassNotRight = 601005;    // 用户密码不正确
  static const int userTypeNotRight = 601006;    // 用户类型不正确
  static const int userEmailOccupied = 601007;   // 邮箱已被占用
  static const int userNotExist = 601008;        // 用户不存在
  static const int accountLocked = 601009;       // 账户已锁定
  static const int loginTooMany = 601010;        // 登录失败次数过多

  // 角色相关 601100-601199
  static const int roleIdentityExist = 601100;   // 角色标识已存在
  static const int roleNameExist = 601101;       // 角色名称已存在
  static const int roleNotExist = 601102;        // 角色不存在
  static const int roleHasUsers = 601103;        // 角色下有用户
  static const int roleDelSystem = 601104;       // 系统角色不可删除

  // 机构人员相关 601200-601299
  static const int orgStaffOrgRequired = 601200; // 机构人员必须关联机构
  static const int memberHasLesson = 601201;     // 当前人员有课程安排

  // 大使相关 601300-601399
  static const int onlyAdminCanSetSenior = 601300; // 只有大使长才能设置大使
}

// =============================================================================
// 班级模块错误码 602000 ~ 602999
// =============================================================================

/// 班级模块错误码
class ServerClassErrorCodes {
  static const int classNotExist = 602001;           // 班级不存在
  static const int userNotInClass = 602002;          // 用户不属于此班级
  static const int classPermissionDenied = 602100;   // 无权限查看排课信息
  static const int classNoScheduled = 602101;        // 该用户未参与任何排课
  static const int teachingStaffPermission = 602102; // 仅大使和管理员可查看教学人员列表
}

// =============================================================================
// 课程模块错误码 603000 ~ 603999
// =============================================================================

/// 课程模块错误码
class ServerCourseErrorCodes {
  // 课程相关 603001-603099
  static const int courseNotExist = 603001;          // 课程不存在
  static const int courseNotInClass = 603002;        // 课程不属于此班级
  static const int coursePermissionDenied = 603100;  // 无权限查看排课信息
  static const int courseNoScheduled = 603101;       // 该用户在此班级未参与排课

  // 课节相关 603200-603299
  static const int lessonNotExist = 603201;          // 课节不存在
  static const int lessonQueryFailed = 603202;       // 查询课节失败
  static const int lessonCreateFailed = 603203;      // 创建课节失败
  static const int lessonUpdateFailed = 603204;      // 更新课节失败
  static const int lessonDeleteFailed = 603205;      // 删除课节失败
  static const int homeworkSubmitFailed = 603206;    // 作业提交失败
}

// =============================================================================
// 机构模块错误码 604000 ~ 604999
// =============================================================================

/// 机构模块错误码
class ServerOrganizationErrorCodes {
  static const int organizationNotExist = 604001;     // 机构不存在
  static const int organizationNameExist = 604002;    // 机构名称已存在
  static const int organizationHasClasses = 604003;   // 机构下有关联班级
  static const int organizationHasMembers = 604004;   // 机构下有关联成员
  static const int organizationHasCommunity = 604005; // 机构下有关联社区
}

// =============================================================================
// 资料中心模块错误码 606000 ~ 606999
// =============================================================================

/// 资料中心模块错误码
class ServerDocumentErrorCodes {
  static const int documentNotExist = 606001;        // 资料不存在
  static const int documentParentNotExist = 606002;  // 父目录不存在
  static const int documentNotFolder = 606003;       // 目标必须是文件夹
  static const int documentNameDuplicate = 606004;   // 同目录下已存在同名资料
  static const int documentFileNotExist = 606005;    // 文件不存在
  static const int documentOnlyFile = 606006;        // 只有文件类型资料才能替换文件
  static const int documentMoveToChild = 606007;     // 不能移动到子目录中
  static const int documentNoPermission = 606008;    // 无权限访问该资料
  static const int documentFolderDownload = 606009;  // 文件夹不能下载
}

// =============================================================================
// 通知模块错误码 607000 ~ 607999
// =============================================================================

/// 通知模块错误码
class ServerNotificationErrorCodes {
  // 通知相关 607001-607099
  static const int notificationNotExist = 607001;     // 通知不存在
  static const int notificationSendFailed = 607002;   // 通知发送失败
  static const int notificationQueryFailed = 607003;  // 查询通知失败
  static const int notificationMarkFailed = 607004;   // 标记通知失败
  static const int notificationDeleteFailed = 607005; // 删除通知失败
  static const int notificationCancelFailed = 607006; // 取消通知失败
  static const int notificationRetryFailed = 607007;  // 重试通知失败
  static const int notificationCancelled = 607008;    // 通知已取消
  static const int notificationExpired = 607009;      // 通知已过期
  static const int invalidTargetType = 607010;        // 无效的目标类型
  static const int noTargetUsers = 607011;            // 未找到目标用户

  // 设备相关 607101-607199
  static const int deviceRegisterFailed = 607101;     // 设备注册失败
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
// 服务器错误码消息映射（支持 i18n）
// =============================================================================

/// 服务器错误码消息映射
///
/// 某些服务器错误码的 msg 不够友好，需要客户端映射为用户可理解的消息
/// 注意：优先使用服务器返回的 msg，此处仅作为 fallback
class ServerErrorMessages {
  /// 中文错误消息映射
  static const Map<int, String> _zhMessages = {
    // 公共错误
    ServerCommonErrorCodes.serverError: '服务器内部错误',
    ServerCommonErrorCodes.authFailed: '认证失败',
    ServerCommonErrorCodes.notFound: '资源未找到',
    ServerCommonErrorCodes.panic: '系统开小差了，请稍后重试',
    ServerCommonErrorCodes.tokenInvalid: 'Token无效',
    ServerCommonErrorCodes.forbidden: '未授权访问',
    ServerCommonErrorCodes.tooManyRequests: '请求过于频繁，请稍后再试',
    ServerCommonErrorCodes.paramsError: '参数错误',
    ServerCommonErrorCodes.verificationCode: '验证码错误或已过期',
    ServerCommonErrorCodes.fileUpload: '文件上传失败',
    ServerCommonErrorCodes.refreshTokenInvalid: '登录已过期，请重新登录',
    ServerCommonErrorCodes.coverData: '数据转换错误',

    // 用户模块
    ServerUserErrorCodes.userInvalid: '用户异常',
    ServerUserErrorCodes.userNameOccupied: '用户名已被占用',
    ServerUserErrorCodes.userNotRight: '用户名或密码不正确',
    ServerUserErrorCodes.userNotActive: '用户未激活',
    ServerUserErrorCodes.userPassNotRight: '密码不正确',
    ServerUserErrorCodes.userTypeNotRight: '用户类型不正确',
    ServerUserErrorCodes.userEmailOccupied: '邮箱已被占用',
    ServerUserErrorCodes.userNotExist: '用户不存在',
    ServerUserErrorCodes.accountLocked: '账户已锁定，请稍后再试',
    ServerUserErrorCodes.loginTooMany: '登录失败次数过多，请稍后再试',

    // 角色相关
    ServerUserErrorCodes.roleIdentityExist: '角色标识已存在',
    ServerUserErrorCodes.roleNameExist: '角色名称已存在',
    ServerUserErrorCodes.roleNotExist: '角色不存在',
    ServerUserErrorCodes.roleHasUsers: '角色下有用户，无法删除',
    ServerUserErrorCodes.roleDelSystem: '系统角色不可删除',

    // 机构人员相关
    ServerUserErrorCodes.orgStaffOrgRequired: '机构人员必须关联机构',
    ServerUserErrorCodes.memberHasLesson: '当前人员有课程安排，建议设置禁用',

    // 大使相关
    ServerUserErrorCodes.onlyAdminCanSetSenior: '只有大使长才能设置大使',

    // 班级模块
    ServerClassErrorCodes.classNotExist: '班级不存在',
    ServerClassErrorCodes.userNotInClass: '用户不属于此班级',
    ServerClassErrorCodes.classPermissionDenied: '无权限查看该用户的排课信息',
    ServerClassErrorCodes.classNoScheduled: '该用户未参与任何排课',
    ServerClassErrorCodes.teachingStaffPermission: '仅大使和管理员可查看教学人员列表',

    // 课程模块
    ServerCourseErrorCodes.courseNotExist: '课程不存在',
    ServerCourseErrorCodes.courseNotInClass: '课程不属于此班级',
    ServerCourseErrorCodes.coursePermissionDenied: '无权限查看该用户的排课信息',
    ServerCourseErrorCodes.courseNoScheduled: '该用户在此班级未参与排课',
    ServerCourseErrorCodes.lessonNotExist: '课节不存在',
    ServerCourseErrorCodes.lessonQueryFailed: '查询课节失败',
    ServerCourseErrorCodes.lessonCreateFailed: '创建课节失败',
    ServerCourseErrorCodes.lessonUpdateFailed: '更新课节失败',
    ServerCourseErrorCodes.lessonDeleteFailed: '删除课节失败',
    ServerCourseErrorCodes.homeworkSubmitFailed: '作业提交失败',

    // 机构模块
    ServerOrganizationErrorCodes.organizationNotExist: '机构不存在',
    ServerOrganizationErrorCodes.organizationNameExist: '机构名称已存在',
    ServerOrganizationErrorCodes.organizationHasClasses: '机构下有关联班级，无法删除',
    ServerOrganizationErrorCodes.organizationHasMembers: '机构下有关联成员，无法删除',
    ServerOrganizationErrorCodes.organizationHasCommunity: '机构下有关联社区，无法删除',

    // 资料中心模块
    ServerDocumentErrorCodes.documentNotExist: '资料不存在',
    ServerDocumentErrorCodes.documentParentNotExist: '父目录不存在',
    ServerDocumentErrorCodes.documentNotFolder: '目标必须是文件夹',
    ServerDocumentErrorCodes.documentNameDuplicate: '同目录下已存在同名资料',
    ServerDocumentErrorCodes.documentFileNotExist: '文件不存在',
    ServerDocumentErrorCodes.documentOnlyFile: '只有文件类型资料才能替换文件',
    ServerDocumentErrorCodes.documentMoveToChild: '不能移动到子目录中',
    ServerDocumentErrorCodes.documentNoPermission: '无权限访问该资料',
    ServerDocumentErrorCodes.documentFolderDownload: '文件夹不能下载',

    // 通知模块
    ServerNotificationErrorCodes.notificationNotExist: '通知不存在',
    ServerNotificationErrorCodes.notificationSendFailed: '通知发送失败',
    ServerNotificationErrorCodes.notificationQueryFailed: '查询通知失败',
    ServerNotificationErrorCodes.notificationMarkFailed: '标记通知失败',
    ServerNotificationErrorCodes.notificationDeleteFailed: '删除通知失败',
    ServerNotificationErrorCodes.notificationCancelFailed: '取消通知失败',
    ServerNotificationErrorCodes.notificationRetryFailed: '重试通知失败',
    ServerNotificationErrorCodes.notificationCancelled: '通知已取消',
    ServerNotificationErrorCodes.notificationExpired: '通知已过期',
    ServerNotificationErrorCodes.invalidTargetType: '无效的目标类型',
    ServerNotificationErrorCodes.noTargetUsers: '未找到目标用户',
    ServerNotificationErrorCodes.deviceRegisterFailed: '设备注册失败',
  };

  /// 英文错误消息映射
  static const Map<int, String> _enMessages = {
    // Common errors
    ServerCommonErrorCodes.serverError: 'Internal server error',
    ServerCommonErrorCodes.authFailed: 'Authentication failed',
    ServerCommonErrorCodes.notFound: 'Resource not found',
    ServerCommonErrorCodes.panic: 'System error, please try again later',
    ServerCommonErrorCodes.tokenInvalid: 'Invalid token',
    ServerCommonErrorCodes.forbidden: 'Access denied',
    ServerCommonErrorCodes.tooManyRequests: 'Too many requests, please try again later',
    ServerCommonErrorCodes.paramsError: 'Invalid parameters',
    ServerCommonErrorCodes.verificationCode: 'Invalid or expired verification code',
    ServerCommonErrorCodes.fileUpload: 'File upload failed',
    ServerCommonErrorCodes.refreshTokenInvalid: 'Session expired, please login again',
    ServerCommonErrorCodes.coverData: 'Data conversion error',

    // User module
    ServerUserErrorCodes.userInvalid: 'User exception',
    ServerUserErrorCodes.userNameOccupied: 'Username already taken',
    ServerUserErrorCodes.userNotRight: 'Invalid username or password',
    ServerUserErrorCodes.userNotActive: 'User not activated',
    ServerUserErrorCodes.userPassNotRight: 'Incorrect password',
    ServerUserErrorCodes.userTypeNotRight: 'Invalid user type',
    ServerUserErrorCodes.userEmailOccupied: 'Email already registered',
    ServerUserErrorCodes.userNotExist: 'User does not exist',
    ServerUserErrorCodes.accountLocked: 'Account locked, please try again later',
    ServerUserErrorCodes.loginTooMany: 'Too many login attempts, please try again later',

    // Role related
    ServerUserErrorCodes.roleIdentityExist: 'Role identity already exists',
    ServerUserErrorCodes.roleNameExist: 'Role name already exists',
    ServerUserErrorCodes.roleNotExist: 'Role does not exist',
    ServerUserErrorCodes.roleHasUsers: 'Role has associated users, cannot delete',
    ServerUserErrorCodes.roleDelSystem: 'System role cannot be deleted',

    // Organization staff related
    ServerUserErrorCodes.orgStaffOrgRequired: 'Organization staff must be associated with an organization',
    ServerUserErrorCodes.memberHasLesson: 'Member has scheduled lessons, consider disabling instead',

    // Ambassador related
    ServerUserErrorCodes.onlyAdminCanSetSenior: 'Only senior ambassadors can set ambassadors',

    // Class module
    ServerClassErrorCodes.classNotExist: 'Class does not exist',
    ServerClassErrorCodes.userNotInClass: 'User does not belong to this class',
    ServerClassErrorCodes.classPermissionDenied: 'No permission to view schedule information',
    ServerClassErrorCodes.classNoScheduled: 'User has no scheduled classes',
    ServerClassErrorCodes.teachingStaffPermission: 'Only ambassadors and administrators can view teaching staff',

    // Course module
    ServerCourseErrorCodes.courseNotExist: 'Course does not exist',
    ServerCourseErrorCodes.courseNotInClass: 'Course does not belong to this class',
    ServerCourseErrorCodes.coursePermissionDenied: 'No permission to view schedule information',
    ServerCourseErrorCodes.courseNoScheduled: 'User has no schedule in this class',
    ServerCourseErrorCodes.lessonNotExist: 'Lesson does not exist',
    ServerCourseErrorCodes.lessonQueryFailed: 'Failed to query lesson',
    ServerCourseErrorCodes.lessonCreateFailed: 'Failed to create lesson',
    ServerCourseErrorCodes.lessonUpdateFailed: 'Failed to update lesson',
    ServerCourseErrorCodes.lessonDeleteFailed: 'Failed to delete lesson',
    ServerCourseErrorCodes.homeworkSubmitFailed: 'Failed to submit homework',

    // Organization module
    ServerOrganizationErrorCodes.organizationNotExist: 'Organization does not exist',
    ServerOrganizationErrorCodes.organizationNameExist: 'Organization name already exists',
    ServerOrganizationErrorCodes.organizationHasClasses: 'Organization has associated classes, cannot delete',
    ServerOrganizationErrorCodes.organizationHasMembers: 'Organization has associated members, cannot delete',
    ServerOrganizationErrorCodes.organizationHasCommunity: 'Organization has associated community, cannot delete',

    // Document center module
    ServerDocumentErrorCodes.documentNotExist: 'Document does not exist',
    ServerDocumentErrorCodes.documentParentNotExist: 'Parent folder does not exist',
    ServerDocumentErrorCodes.documentNotFolder: 'Target must be a folder',
    ServerDocumentErrorCodes.documentNameDuplicate: 'Document with same name already exists in this folder',
    ServerDocumentErrorCodes.documentFileNotExist: 'File does not exist',
    ServerDocumentErrorCodes.documentOnlyFile: 'Only file type documents can be replaced',
    ServerDocumentErrorCodes.documentMoveToChild: 'Cannot move to a subfolder',
    ServerDocumentErrorCodes.documentNoPermission: 'No permission to access this document',
    ServerDocumentErrorCodes.documentFolderDownload: 'Folders cannot be downloaded',

    // Notification module
    ServerNotificationErrorCodes.notificationNotExist: 'Notification does not exist',
    ServerNotificationErrorCodes.notificationSendFailed: 'Failed to send notification',
    ServerNotificationErrorCodes.notificationQueryFailed: 'Failed to query notification',
    ServerNotificationErrorCodes.notificationMarkFailed: 'Failed to mark notification',
    ServerNotificationErrorCodes.notificationDeleteFailed: 'Failed to delete notification',
    ServerNotificationErrorCodes.notificationCancelFailed: 'Failed to cancel notification',
    ServerNotificationErrorCodes.notificationRetryFailed: 'Failed to retry notification',
    ServerNotificationErrorCodes.notificationCancelled: 'Notification has been cancelled',
    ServerNotificationErrorCodes.notificationExpired: 'Notification has expired',
    ServerNotificationErrorCodes.invalidTargetType: 'Invalid target type',
    ServerNotificationErrorCodes.noTargetUsers: 'No target users found',
    ServerNotificationErrorCodes.deviceRegisterFailed: 'Device registration failed',
  };

  /// 获取用户友好的错误消息
  ///
  /// [code] 服务器错误码
  /// [serverMsg] 服务器返回的原始消息
  /// [defaultMsg] 默认消息（当无映射且服务器消息为空时使用）
  ///
  /// 优先级：映射消息 > 服务器消息 > 默认消息
  static String getMessage(int code, String serverMsg, [String defaultMsg = '操作失败']) {
    // 优先使用客户端预定义的映射消息（中文）
    if (_zhMessages.containsKey(code)) {
      return _zhMessages[code]!;
    }

    // 其次使用服务器返回的消息（如果非空）
    if (serverMsg.isNotEmpty) {
      return serverMsg;
    }

    // 最后使用默认消息
    return defaultMsg;
  }

  /// 获取本地化的错误消息
  ///
  /// [code] 服务器错误码
  /// [serverMsg] 服务器返回的原始消息
  /// [languageCode] 语言代码（'zh' 或 'en'）
  /// [defaultMsg] 默认消息
  ///
  /// 优先级：本地化映射消息 > 服务器消息 > 默认消息
  static String getLocalizedMessage(
    int code,
    String serverMsg, {
    String languageCode = 'zh',
    String? defaultMsg,
  }) {
    // 根据语言选择消息映射
    final messages = languageCode == 'en' ? _enMessages : _zhMessages;
    final fallbackDefault = languageCode == 'en' ? 'Operation failed' : '操作失败';

    // 优先使用客户端预定义的映射消息
    if (messages.containsKey(code)) {
      return messages[code]!;
    }

    // 其次使用服务器返回的消息（如果非空）
    if (serverMsg.isNotEmpty) {
      return serverMsg;
    }

    // 最后使用默认消息
    return defaultMsg ?? fallbackDefault;
  }
}
