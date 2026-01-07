import 'environment_config.dart';

/// 应用配置类
///
/// 管理可配置的限制值，后续可能由 API 下发
class AppConfig {
  AppConfig._();
  //TODO: 这些是品牌相关的内容，不属于配置，实际不应该放在这里。这里是配置项，是应用相关的内容。
  // ========== 应用信息 ==========
  // 📍 统一在此处修改应用品牌信息
  // 🔍 搜索关键词: APP_INFO, 应用信息, 品牌信息

  /// [APP_INFO] 应用名称
  static const String appName = 'Light';

  /// [APP_INFO] 应用短标语（用于空间较窄的地方，如侧边栏）
  static const String appTagline = '教育平台';

  /// [APP_INFO] 应用简介/Slogan（完整版）
  static const String appSlogan = '集"教学、管理、互动"于一体的闭环式教学平台';

  /// [APP_INFO] 应用描述（较长文案）
  static const String appDescription =
      '本系统构建一个集"教学、管理、互动"于一体的闭环式教学App，以支撑教学的全流程数字化管理，提升教学效果与运营效率。';

  /// [APP_INFO] 支持邮箱
  static const String supportEmail = 'walkinlight.ai@gmail.com';

  /// [APP_INFO] 官网地址（可选，暂未上线时设为 null）
  static const String? websiteUrl = null;

  /// [APP_INFO] 客服电话（可选）
  static const String? supportPhone = null; // TODO: 如需要，填写客服电话

  /// [APP_INFO] 版权信息
  static String get copyright =>
      '© ${DateTime.now().year} $appName. All rights reserved.';

  /// [APP_INFO] 日志 Tag
  static const String logTag = appName;

  // ========== 服务器地址 ==========
  // 📍 服务器地址由 EnvironmentConfig 统一管理
  // 📍 切换环境使用: --dart-define=ENV=dev/staging/production
  //
  // 环境配置:
  // - 开发环境 (dev):     https://114.55.60.47:7799
  // - 预发环境 (staging): https://114.55.60.47:9933
  // - 正式环境 (prod):    待配置

  /// API Base URL
  ///
  /// 从 EnvironmentConfig 获取，根据编译参数自动切换
  /// 使用方式: --dart-define=ENV=dev/staging/production
  static String get apiBaseUrl => EnvironmentConfig.apiBaseUrl;

  /// 上传服务 Base URL
  ///
  /// 文件上传接口的服务器地址
  static String get uploadServiceBaseUrl => EnvironmentConfig.uploadServiceBaseUrl;

  /// CDN Base URL
  ///
  /// 用于拼接已上传文件的完整 URL
  /// 例如: 如果服务器返回相对路径 '/uploads/image.jpg'
  /// 完整 URL = cdnBaseUrl + '/uploads/image.jpg'
  static String get cdnBaseUrl => EnvironmentConfig.cdnBaseUrl;

  /// 本地开发服务器地址（Mock 服务器）
  static const String mockServerUrl = 'http://localhost:8080';

  // ========== 文件上传 ==========

  /// 最大文件大小 (MB)
  static const int maxFileSizeMB = 50;

  /// 支持的文件类型
  static const List<String> supportedFileTypes = [
    'pdf',
    'ppt',
    'pptx',
    'png',
    'jpeg',
    'jpg',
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

  // ========== 后续可能改为从 API 获取 ==========
  // static Future<void> fetchFromApi() async {
  //   // 从服务器获取配置
  // }
}
