/// 应用配置类
///
/// 管理可配置的限制值，后续可能由 API 下发
class AppConfig {
  AppConfig._();

  // ========== 应用信息 ==========
  // 📍 统一在此处修改应用品牌信息
  // 🔍 搜索关键词: APP_INFO, 应用信息, 品牌信息

  /// [APP_INFO] 应用名称
  static const String appName = 'Light';

  /// [APP_INFO] 应用短标语（用于空间较窄的地方，如侧边栏）
  static const String appTagline = '教育平台'; // TODO: 替换为正式文案

  /// [APP_INFO] 应用简介/Slogan（完整版）
  static const String appSlogan = '专业的在线教育平台'; // TODO: 替换为正式文案

  /// [APP_INFO] 应用描述（较长文案）
  static const String appDescription = '真实文案待提供'; // TODO: 替换为正式文案

  /// [APP_INFO] 支持邮箱
  static const String supportEmail = 'support@light.com'; // TODO: 替换为真实邮箱

  /// [APP_INFO] 官网地址
  static const String websiteUrl = 'www.light.com'; // TODO: 替换为真实官网

  /// [APP_INFO] 客服电话（可选）
  static const String? supportPhone = null; // TODO: 如需要，填写客服电话

  /// [APP_INFO] 版权信息
  static String get copyright =>
      '© ${DateTime.now().year} $appName. All rights reserved.';

  /// [APP_INFO] 日志 Tag
  static const String logTag = appName;

  // ========== 服务器地址 ==========
  // 📍 统一在此处修改服务器地址，切换环境只需修改这一处

  /// 生产服务器地址
  ///
  /// 当前使用自签名 HTTPS，后续会更换为正式域名
  /// 修改此值会同时影响: API请求、文件上传、CDN地址
  static const String productionServerUrl = 'https://114.55.60.47:7799';

  /// 本地开发服务器地址
  static const String mockServerUrl = 'http://localhost:8080';

  /// API Base URL
  ///
  /// Debug 模式使用本地 Mock 服务器，Release 使用生产服务器
  /// 可通过 --dart-define=USE_MOCK=false 强制使用生产服务器
  static const String apiBaseUrl = productionServerUrl;

  /// 上传服务 Base URL
  ///
  /// 文件上传接口的服务器地址
  static const String uploadServiceBaseUrl = productionServerUrl;

  /// CDN Base URL
  ///
  /// 用于拼接已上传文件的完整 URL
  /// 例如: 如果服务器返回相对路径 '/uploads/image.jpg'
  /// 完整 URL = cdnBaseUrl + '/uploads/image.jpg'
  static const String cdnBaseUrl = productionServerUrl;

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
