/// 应用常量
///
/// 包含品牌信息和业务限制，编译时确定，不可修改。
///
/// 结构说明：
/// - [AppBrand]: 品牌信息（应用名称、标语、版权等）
/// - [AppLimits]: 业务限制（文件大小、分页等）
library;

// ============================================================================
// 品牌信息
// ============================================================================

/// 应用品牌信息
///
/// 统一管理应用的品牌标识、版权信息等。
/// 修改应用名称时只需在此处修改。
class AppBrand {
  AppBrand._();

  /// 应用名称
  static const String name = 'Light';

  /// 应用短标语（用于空间较窄的地方，如侧边栏）
  static const String tagline = '教育平台';

  /// 应用简介/Slogan（完整版）
  static const String slogan = '集"教学、管理、互动"于一体的闭环式教学平台';

  /// 应用描述（较长文案）
  static const String description =
      '本系统构建一个集"教学、管理、互动"于一体的闭环式教学App，以支撑教学的全流程数字化管理，提升教学效果与运营效率。';

  /// 支持邮箱
  static const String supportEmail = 'walkinlight.ai@gmail.com';

  /// 官网地址（可选，暂未上线时设为 null）
  static const String? websiteUrl = null;

  /// 客服电话（可选）
  static const String? supportPhone = null;

  /// 版权信息
  static String get copyright =>
      '© ${DateTime.now().year} $name. All rights reserved.';

  /// 日志 Tag
  static const String logTag = name;
}

// ============================================================================
// 业务限制
// ============================================================================

/// 业务限制常量
///
/// 管理可配置的限制值，后续可能由 API 下发。
/// 目前为编译时常量。
class AppLimits {
  AppLimits._();

  // ========== 文件上传 ==========

  /// 最大文件大小 (MB)
  static const int maxFileSizeMB = 100;

  /// 支持的文件类型
  static const List<String> supportedFileTypes = [
    'pdf',
    'ppt',
    'pptx',
    'doc',
    'docx',
    'xls',
    'xlsx',
    'png',
    'jpeg',
    'jpg',
    'gif',
    'mp4',
    'mp3',
  ];

  // ========== 图片 ==========

  /// 问题反馈最大图片数量
  static const int maxFeedbackImages = 4;

  /// 图片压缩质量 (low/medium/high)
  static const String imageCompressionQuality = 'medium';

  // ========== 文本 ==========

  /// 问题反馈最大字符数
  static const int maxFeedbackChars = 500;

  /// 作业要求最大字符数
  static const int maxHomeworkDescriptionChars = 2000;

  /// IM 消息最大长度
  static const int maxMessageLength = 5000;

  // ========== 作业 ==========

  /// 作业标题最大字符数
  static const int maxHomeworkTitleChars = 100;

  /// 作业附件最大数量
  static const int maxHomeworkAttachments = 5;

  // ========== 分页 ==========

  /// 默认每页条数
  static const int defaultPageSize = 20;

  // ========== 直播课 ==========

  /// 直播课提前进入时间（分钟）
  ///
  /// 允许学生提前进入直播间准备
  static const int liveEarlyEntryMinutes = 30;
}

// ============================================================================
// 开发配置
// ============================================================================

/// 开发/调试相关常量
class AppDev {
  AppDev._();

  /// 本地开发服务器地址（Mock 服务器）
  static const String mockServerUrl = 'http://localhost:8080';
}
