/// IM 模块统一配置
///
/// 收集所有可配置参数，支持环境差异化配置
/// XMPP 服务器地址和端口由 AppSettings 统一管理
///
/// 使用方式:
/// ```dart
/// final config = ref.watch(imConfigProvider);
/// final delay = Duration(seconds: config.reconnectBaseDelaySec);
/// ```
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import 'package:arise_edx/core/config/app_settings.dart';
import 'package:arise_edx/core/config/dist_config.dart';

// DataSourceMode 已通过 AppSettings 导出，此处重新导出保持向后兼容
export '../../data/features/conversations/datasources/data_source_mode.dart';

// XmppTransport 已移至 core/config/app_settings.dart
// 此处重新导出以保持向后兼容
export 'package:arise_edx/core/config/app_settings.dart' show XmppTransport;

// 兼容别名
@Deprecated('Use XmppTransport instead')
typedef TransportType = XmppTransport;

/// IM 模块配置
class ImConfig {
  // === XMPP 连接相关 ===
  //
  // 设计决策：
  // 1. 连接 URL 直接定义（不再分散为 host/port/path）
  // 2. MUC/Upload 等服务域名从用户 JID 动态获取（见 JidHelper）
  //

  /// XMPP TCP 连接 URL
  ///
  /// 格式: host:port（底层使用 STARTTLS 加密）
  final String xmppTcpUrl;

  /// XMPP WebSocket 连接 URL
  ///
  /// 格式: wss://domain:port/path（完整 URL）
  final String xmppWebsocketUrl;

  // === 连接相关 ===

  /// 最大重连尝试次数
  final int maxReconnectAttempts;

  /// 重连基础延迟（秒），实际延迟 = base * (attempt + 1)
  final int reconnectBaseDelaySec;

  /// 连接超时时间（秒）
  final int connectionTimeoutSec;

  // === 心跳检测 (XEP-0199 Ping) ===

  /// 是否启用 XMPP Ping 心跳检测
  final bool pingEnabled;

  /// Ping 间隔（秒）- 默认值（兼容旧代码）
  /// 默认 30 秒，建议 30-120 秒
  final int pingIntervalSec;

  /// Ping 最小间隔（秒）- UI 活跃时使用
  ///
  /// 当用户正在与应用交互时，使用较短的心跳间隔
  /// 确保消息能及时送达
  ///
  /// 参考：Conversations PING_MIN_INTERVAL = 30
  final int pingMinIntervalSec;

  /// Ping 最大间隔（秒）- 后台空闲时使用
  ///
  /// 当应用在后台或用户无交互时，使用较长的心跳间隔
  /// 减少电量消耗
  ///
  /// 🔧 优化：从 300s 调整为 120s
  /// 原因：移动端后台 5 分钟后 NAT/防火墙可能关闭空闲连接
  /// 120s 间隔可以更好维持 NAT 映射，减少回前台时的断线概率
  ///
  /// 参考：Conversations PING_MAX_INTERVAL = 300（但移动端建议更短）
  final int pingMaxIntervalSec;

  /// Ping 超时时间（秒）- 正常模式
  /// 超过此时间未收到响应则认为连接断开
  final int pingTimeoutSec;

  /// Ping 低超时时间（秒）- 推送唤醒后使用
  ///
  /// 收到推送通知后，需要快速验证 XMPP 连接是否存活
  /// 使用更短的超时时间以快速失败并触发重连
  ///
  /// 参考：Conversations LOW_PING_TIMEOUT = 1
  final int lowPingTimeoutSec;

  /// 网络恢复后延迟 Ping 时间（秒）
  ///
  /// 网络连接恢复后，不立即发送 Ping，而是等待一段时间
  /// 让网络稳定后再验证连接，避免误判
  ///
  /// 参考：Conversations POST_CONNECTIVITY_CHANGE_PING_INTERVAL = 30
  final int postConnectivityChangePingDelaySec;

  // === 🔧 前台恢复优化 ===

  /// 预判性重连阈值（秒）
  ///
  /// 后台时间超过此阈值时，回前台后直接断开重建连接
  /// 不依赖 Ping 检测，最快恢复连接
  ///
  /// 原因：移动端后台超过 5 分钟后，TCP 连接很可能已被 NAT/防火墙静默关闭
  /// 与其等待 Ping 超时再重连，不如直接重建连接更快
  ///
  /// 默认 300 秒（5 分钟）
  final int predictiveReconnectThresholdSec;

  /// 快速恢复 Ping 超时（秒）
  ///
  /// 回前台时使用的快速 Ping 超时时间
  /// 比正常 Ping 超时更短，快速失败快速重连
  ///
  /// 默认 2 秒（比 lowPingTimeoutSec 略长，给网络恢复一点时间）
  final int fastRecoveryPingTimeoutSec;

  /// 快速恢复模式下单次失败即重连
  ///
  /// 启用后，回前台的快速验证 Ping 失败一次即触发重连
  /// 不等待第二次失败（正常模式需要连续 2 次失败）
  ///
  /// 默认 true
  final bool fastRecoverySingleFailReconnect;

  // === 持久化相关 ===

  /// 持久化队列最大大小
  final int persistenceQueueMaxSize;

  /// enqueue 超时时间（秒）
  /// 防止队列满时无限期等待
  final int enqueueTimeoutSec;

  /// flush 轮询间隔（毫秒）
  final int flushPollIntervalMs;

  // === 消息相关 ===

  /// 消息预览最大长度
  final int messagePreviewMaxLength;

  /// 消息最大字符数
  ///
  /// 超过此长度的消息将无法发送，提示用户精简内容
  /// 参考主流 IM：微信 4096、Telegram 4096、WhatsApp 65536
  final int messageMaxLength;

  /// 消息撤回时限（分钟）
  final int messageRetractLimitMin;

  /// 消息发送超时（秒）
  final int messageSendTimeoutSec;

  /// 失败消息最大重试次数
  ///
  /// 消息发送失败后，自动重试的最大次数
  /// 达到此次数后，消息将不再自动重发，需要用户手动触发
  final int maxMessageRetryCount;

  /// 失败消息重试过期时间（小时）
  ///
  /// 超过此时间的失败消息将不再自动重试
  /// 防止过旧的消息被重发导致用户困惑
  final int messageRetryExpireHours;

  // === 联系人/Roster 相关 ===

  /// 创建单聊时是否自动添加对方到 Roster
  ///
  /// 启用后，开始与某人聊天时会自动发送好友订阅请求
  /// 这确保了对方能看到你的在线状态，并建立双向联系
  final bool autoAddToRosterOnChat;

  // === 回执相关 (XEP-0184) ===

  /// 单聊是否请求回执
  ///
  /// 启用后，发送单聊消息时会包含 `<request xmlns="urn:xmpp:receipts"/>`
  /// 对方收到后应发送回执，我们收到回执后更新消息状态为 delivered
  final bool requestReceiptForChat;

  /// 群聊是否请求回执
  ///
  /// 通常群聊不请求回执，因为会产生大量回执消息
  final bool requestReceiptForGroupchat;

  /// 收到消息时是否自动发送回执
  ///
  /// 启用后，当收到带有 `<request/>` 的消息时，自动发送回执
  final bool autoSendReceipt;

  // === UI 相关 ===

  /// 错误提示持续时间（毫秒）
  final int errorToastDurationMs;

  /// 聊天状态 debounce（毫秒）
  final int chatStateDebounceMs;

  /// 默认加载消息数量
  final int defaultMessageLoadLimit;

  // === 数据同步相关 ===

  /// MAM 初始同步每会话消息数
  final int mamInitialSyncLimit;

  /// 同步响应等待时间（毫秒）
  /// Roster/Bookmarks 请求后等待服务器处理的时间
  final int syncResponseWaitMs;

  /// MAM 批量请求并发数
  final int mamBatchConcurrency;

  /// MAM 批次间延迟（毫秒）
  final int mamBatchDelayMs;

  /// MAM Metadata 查询超时（毫秒）
  ///
  /// Gap Detection 时查询服务器最新 stanzaId 的超时时间
  /// 默认 5000ms，比 syncResponseWaitMs 更长，因为 MAM Metadata 查询较慢
  final int mamMetadataTimeoutMs;

  /// MAM 分页大小
  ///
  /// 每次 MAM 查询请求的最大消息数
  /// 参考：XEP-0313 RSM (Result Set Management)
  /// 默认 50 条，与 defaultMessageLoadLimit 保持一致
  final int mamPageSize;

  /// MAM 请求超时（秒）
  ///
  /// 单次 MAM 分页请求的超时时间
  /// 比 messageSendTimeoutSec 更长，因为 MAM 查询涉及服务器历史检索
  /// 默认 30 秒
  final int mamTimeoutSeconds;

  // === MAM Catchup 上限（Phase 3）===

  /// MAM Catchup 天数上限
  ///
  /// 离线超过此天数后，只同步最近 N 天的消息
  /// 超出部分标记 hasMessagesLeftOnServer = true，用户可手动加载
  ///
  /// 参考：Conversations 项目 Config.MAM_MAX_CATCHUP（3 天）
  final int mamCatchupDays;

  /// MAM Catchup 消息数上限
  ///
  /// 单次 Catchup 同步的最大消息数
  /// 超过此数量后停止同步，标记 hasMessagesLeftOnServer = true
  ///
  /// 参考：Conversations 项目 Config.MAM_MAX_MESSAGES（750 条）
  final int mamCatchupMaxMessages;

  /// 成员同步缓存过期天数
  ///
  /// 超过此天数未同步的班级群将在后台自动重新同步成员信息
  /// 默认 30 天
  final int memberSyncExpiryDays;

  // === MUC 群组发现相关 ===

  /// 是否启用 MUC Affiliation 群组发现（客户端回退方案）
  ///
  /// 当用户被群主通过 Affiliation 添加为群成员时，服务器可能不会
  /// 自动将该群添加到用户的 Bookmarks。此配置启用客户端回退方案：
  ///
  /// 1. 被动监听：监听 MUC 邀请消息（XEP-0249 Direct MUC Invitations）
  /// 2. 主动查询：登录时查询 MUC 服务获取用户已加入的群组
  ///
  /// 默认关闭（服务器已处理），仅在服务器不支持时启用
  final bool discoverAffiliatedGroups;

  // === 文件上传相关 (XEP-0363) ===
  //
  // 注意: httpUploadDomain 从 ImSession.httpUploadDomain 获取（统一来源）

  /// 传输类型
  ///
  /// 决定使用 TCP 还是 WebSocket 连接 XMPP 服务器
  /// - [XmppTransport.tcp]: 传统 TCP 连接，延迟低
  /// - [XmppTransport.websocket]: WebSocket 连接，可穿透防火墙
  ///
  /// 默认使用 TCP，国内访问海外服务器建议使用 WebSocket
  final XmppTransport transportType;

  /// 文件上传超时（秒）
  final int fileUploadTimeoutSec;

  /// IM 最大文件大小（MB）
  ///
  /// IM 聊天中发送文件的大小限制
  /// 与 AppLimits.maxFileSizeMB 保持一致
  final int imMaxFileSizeMb;

  /// IM 最大图片大小（MB）
  ///
  /// 图片会经过压缩处理，此限制应用于压缩后的大小
  /// 超过此大小会拒绝发送
  final int imMaxImageSizeMb;

  /// IM 最大视频大小（MB）
  ///
  /// 视频不压缩，直接上传原文件
  /// 超过此大小会拒绝发送
  final int imMaxVideoSizeMb;

  /// IM 图片压缩质量 (0-100)
  ///
  /// 85 约等于 AppConfig 的 'medium' 质量
  final int imImageCompressionQuality;

  /// IM 缩略图最大尺寸（像素）
  final int imThumbnailMaxSize;

  /// 是否允许自签名证书
  ///
  /// - 开发/预发环境: true（自签名证书）
  /// - 生产环境: false（正式证书）
  ///
  /// 由 AppSettings.allowSelfSignedCert 根据 ServerEnv 自动判断
  final bool allowSelfSignedCert;

  // === Debug 相关 ===

  /// 启用 IM Debug UI 功能
  ///
  /// 使用统一的 DistConfig.shouldShowDebugFeatures 编译时常量
  ///
  /// 为什么使用编译时常量?
  /// - 苹果审核: 如果 debug 代码在二进制包中（即使被禁用），可能被拒
  /// - 编译时常量: Dart 编译器会完全移除不可达代码（死代码消除）
  /// - 审核模式下: debug 相关代码完全不存在于最终 ipa 包中
  ///
  /// 控制的调试入口:
  /// - 头像长按显示 Debug 信息
  /// - 群设置页 Debug 按钮
  /// - 消息列表长按未读角标
  ///
  /// ⚠️ 不包括: 关于页点5次导出日志（该功能始终启用，用于收集测试反馈）
  ///
  /// 控制逻辑: DistConfig.shouldShowDebugFeatures
  /// - Debug 开发: 启用
  /// - Profile 内测: 启用
  /// - Profile 审核: 禁用（DIST=appstore 构建）
  /// - Release 正式: 强制禁用
  final bool enableImDebugFeatures;

  // === 统计相关 ===

  /// 端到端时延警告阈值（毫秒）
  final int warnTotalLatencyMs;

  /// 持久化时延警告阈值（毫秒）
  final int warnPersistLatencyMs;

  /// 队列深度警告阈值
  final int warnQueueDepth;

  /// 错误率警告阈值
  final double warnErrorRate;

  // === 数据源相关 (多数据源架构) ===

  /// 会话列表数据源模式
  ///
  /// 支持两种模式：
  /// - [DataSourceMode.hybridClassId]: ClassId + XMPP 混合模式（当前默认，staging/prod）
  /// - [DataSourceMode.apiIncremental]: 全 API 增量混合模式（目标模式，dev）
  ///
  /// 用于社群改造时渐进式迁移数据源
  final DataSourceMode conversationListMode;

  /// 是否启用数据源一致性验证
  ///
  /// 启用后，会同时从两个数据源获取数据并对比差异
  /// 用于灰度发布时监控数据一致性
  ///
  /// 注意：会增加网络请求和计算开销，生产环境慎用
  final bool enableConsistencyValidation;

  /// 一致性验证采样率 (0.0 - 1.0)
  ///
  /// 控制触发一致性验证的概率
  /// - 0.0: 完全禁用
  /// - 0.1: 10% 概率触发
  /// - 1.0: 每次都触发
  ///
  /// 用于灰度阶段逐步提高验证覆盖率
  final double consistencyValidationSampleRate;

  const ImConfig({
    // XMPP 连接 URL（默认值为开发环境，实际值由 AppSettings 提供）
    this.xmppTcpUrl = '114.55.60.47:5222',
    this.xmppWebsocketUrl = 'wss://114.55.60.47:5443/ws',
    this.transportType = XmppTransport.tcp, // 默认 TCP，国内访问海外可切换为 websocket
    // 连接
    this.maxReconnectAttempts = 5, // 拍照等短时前后台切换需要足够重连次数
    this.reconnectBaseDelaySec = 2,
    this.connectionTimeoutSec = 30,
    // 心跳检测 (XEP-0199) - 参考 Conversations Config.java
    this.pingEnabled = true,
    this.pingIntervalSec = 30, // 默认值（兼容旧代码）
    this.pingMinIntervalSec = 30, // UI 活跃时：30s，防止 NAT 超时
    this.pingMaxIntervalSec = 120, // 🔧 优化：后台 2 分钟（原 5 分钟），减少 NAT 超时断线
    this.pingTimeoutSec = 15, // 正常模式：15s 超时
    this.lowPingTimeoutSec = 1, // 推送唤醒后：1s 快速验证
    this.postConnectivityChangePingDelaySec = 30, // 网络恢复后延迟 30s
    // 🔧 前台恢复优化
    this.predictiveReconnectThresholdSec = 300, // 后台超过 5 分钟直接重连
    this.fastRecoveryPingTimeoutSec = 2, // 快速验证 2 秒超时
    this.fastRecoverySingleFailReconnect = true, // 单次失败即重连
    // 持久化
    this.persistenceQueueMaxSize = 100,
    this.enqueueTimeoutSec = 30,
    this.flushPollIntervalMs = 10,
    // 消息
    this.messagePreviewMaxLength = 50,
    this.messageMaxLength = 5000,
    this.messageRetractLimitMin = 2,
    this.messageSendTimeoutSec = 30,
    this.maxMessageRetryCount = 3,
    this.messageRetryExpireHours = 24,
    // 联系人/Roster
    this.autoAddToRosterOnChat = true,
    // 回执 (XEP-0184)
    this.requestReceiptForChat = true,
    this.requestReceiptForGroupchat = false,
    this.autoSendReceipt = true,
    // UI
    this.errorToastDurationMs = 3000,
    this.chatStateDebounceMs = 300,
    this.defaultMessageLoadLimit = 50,
    // 数据同步
    this.mamInitialSyncLimit = 20,
    this.syncResponseWaitMs = 1500, // 增加等待时间确保 IQ 响应被处理
    this.mamBatchConcurrency = 5,
    this.mamBatchDelayMs = 200,
    this.mamMetadataTimeoutMs = 5000, // MAM Metadata 查询 5 秒超时
    this.mamPageSize = 50, // MAM 分页大小，与 defaultMessageLoadLimit 一致
    this.mamTimeoutSeconds = 30, // MAM 分页请求超时 30 秒
    this.mamCatchupDays = 3, // Catchup 最多同步 3 天（参考 Conversations）
    this.mamCatchupMaxMessages = 750, // Catchup 最多 750 条消息（参考 Conversations）
    this.memberSyncExpiryDays = 30, // 成员同步缓存 30 天
    // MUC 群组发现
    this.discoverAffiliatedGroups = true, // 启用客户端回退方案
    // 文件上传 (XEP-0363) - httpUploadDomain 从用户 JID 动态获取
    this.fileUploadTimeoutSec = 120,
    this.imMaxFileSizeMb = 50, // 与 AppLimits.maxFileSizeMB 一致
    this.imMaxImageSizeMb = 15, // 图片压缩后限制 15MB（适应高端手机大图）
    this.imMaxVideoSizeMb = 50, // 视频不压缩，限制 50MB
    this.imImageCompressionQuality = 85, // 约等于 AppConfig 的 'medium'
    this.imThumbnailMaxSize = 200,
    this.allowSelfSignedCert = true, // 实际值由 fromSettings() 从 AppSettings 获取
    // Debug - 使用统一的 DistConfig
    this.enableImDebugFeatures = DistConfig.shouldShowDebugFeatures,
    // 统计
    this.warnTotalLatencyMs = 500,
    this.warnPersistLatencyMs = 100,
    this.warnQueueDepth = 50,
    this.warnErrorRate = 0.05,
    // 数据源 (多数据源架构)
    this.conversationListMode = DataSourceMode.hybridClassId, // 当前默认模式
    this.enableConsistencyValidation = false, // 默认关闭
    this.consistencyValidationSampleRate = 0.0, // 默认不采样
  });

  /// 开发环境配置
  static const dev = ImConfig(
    connectionTimeoutSec: 10, // 更短超时
    maxReconnectAttempts: 5, // 拍照等前后台切换场景需要足够重连次数
    messageSendTimeoutSec: 10, // 更短发送超时
    fileUploadTimeoutSec: 300, // 大文件上传需要更长时间 (5分钟)
  );

  /// 生产环境配置
  static const prod = ImConfig(); // 使用默认值

  /// 测试环境配置
  static const test = ImConfig(
    maxReconnectAttempts: 1,
    reconnectBaseDelaySec: 0, // 无延迟
    enqueueTimeoutSec: 5, // 快速超时
    flushPollIntervalMs: 1, // 快速 flush
    chatStateDebounceMs: 0, // 无 debounce
    messageSendTimeoutSec: 1, // 快速超时
  );

  /// 根据当前环境获取配置
  ///
  /// 从 AppSettings 获取 XMPP 连接 URL 和传输类型
  /// 其他配置根据 Debug/Release 模式选择
  ///
  /// 环境切换方式: --dart-define=ENV=dev/staging/production
  /// 传输类型切换: env_switch_page UI 或 AppSettings.xmppTransport.save()
  factory ImConfig.forCurrentEnvironment() {
    // 基础配置：Release 模式使用 prod，其他使用 dev
    final baseConfig = kReleaseMode ? prod : dev;

    // 从 AppSettings 获取所有可配置参数
    return baseConfig.copyWith(
      xmppTcpUrl: AppSettings.xmppTcpUrl,
      xmppWebsocketUrl: AppSettings.xmppWebsocketUrl,
      transportType: AppSettings.currentTransport,
      allowSelfSignedCert: AppSettings.allowSelfSignedCert,
      // 数据源模式从 AppSettings 获取（支持运行时切换）
      conversationListMode: AppSettings.currentDataSourceMode,
    );
  }

  // === 便捷方法 ===
  //
  // 注意: buildJid() 已移至 ImSession，因为 domain 应从登录后的 userBareJid 获取
  // 使用: ref.watch(imSessionProvider)?.buildJid(userId)
  //

  /// 运行时实例唯一 ID（应用启动时生成，整个生命周期不变）
  ///
  /// 用于 XMPP resource，确保同一用户多设备/多实例可同时在线
  /// 使用 UUID v4 前 8 位，足够避免冲突
  static final String _instanceId = const Uuid().v4().substring(0, 8);

  /// 获取当前平台的 XMPP resource 名称
  ///
  /// 格式: {platform}_{instanceId}
  /// 示例: mac_a1b2c3d4, iphone_e5f6g7h8, web_12345678
  ///
  /// 平台名称:
  /// - iOS: 'iphone'
  /// - Android: 'android'
  /// - macOS: 'mac'
  /// - Windows: 'windows'
  /// - Linux: 'linux'
  /// - Web: 'web'
  /// - Fuchsia: 'fuchsia'
  /// - 未知: 'unknown'
  static String get platformResource {
    final platform = _platformName;
    return '${platform}_$_instanceId';
  }

  /// 获取平台名称（内部使用）
  static String get _platformName {
    if (kIsWeb) return 'web';
    if (Platform.isIOS) return 'iphone';
    if (Platform.isAndroid) return 'android';
    if (Platform.isMacOS) return 'mac';
    if (Platform.isWindows) return 'windows';
    if (Platform.isLinux) return 'linux';
    if (Platform.isFuchsia) return 'fuchsia';
    return 'unknown';
  }

  /// 复制并修改配置
  ImConfig copyWith({
    String? xmppTcpUrl,
    String? xmppWebsocketUrl,
    XmppTransport? transportType,
    int? maxReconnectAttempts,
    int? reconnectBaseDelaySec,
    int? connectionTimeoutSec,
    bool? pingEnabled,
    int? pingIntervalSec,
    int? pingMinIntervalSec,
    int? pingMaxIntervalSec,
    int? pingTimeoutSec,
    int? lowPingTimeoutSec,
    int? postConnectivityChangePingDelaySec,
    int? predictiveReconnectThresholdSec,
    int? fastRecoveryPingTimeoutSec,
    bool? fastRecoverySingleFailReconnect,
    int? persistenceQueueMaxSize,
    int? enqueueTimeoutSec,
    int? flushPollIntervalMs,
    int? messagePreviewMaxLength,
    int? messageMaxLength,
    int? messageRetractLimitMin,
    int? messageSendTimeoutSec,
    int? maxMessageRetryCount,
    int? messageRetryExpireHours,
    bool? autoAddToRosterOnChat,
    bool? requestReceiptForChat,
    bool? requestReceiptForGroupchat,
    bool? autoSendReceipt,
    int? errorToastDurationMs,
    int? chatStateDebounceMs,
    int? defaultMessageLoadLimit,
    int? mamInitialSyncLimit,
    int? syncResponseWaitMs,
    int? mamBatchConcurrency,
    int? mamBatchDelayMs,
    int? mamMetadataTimeoutMs,
    int? mamPageSize,
    int? mamTimeoutSeconds,
    int? mamCatchupDays,
    int? mamCatchupMaxMessages,
    int? memberSyncExpiryDays,
    bool? discoverAffiliatedGroups,
    int? fileUploadTimeoutSec,
    int? imMaxFileSizeMb,
    int? imMaxImageSizeMb,
    int? imMaxVideoSizeMb,
    int? imImageCompressionQuality,
    int? imThumbnailMaxSize,
    bool? allowSelfSignedCert,
    bool? enableImDebugFeatures,
    int? warnTotalLatencyMs,
    int? warnPersistLatencyMs,
    int? warnQueueDepth,
    double? warnErrorRate,
    DataSourceMode? conversationListMode,
    bool? enableConsistencyValidation,
    double? consistencyValidationSampleRate,
  }) {
    return ImConfig(
      xmppTcpUrl: xmppTcpUrl ?? this.xmppTcpUrl,
      xmppWebsocketUrl: xmppWebsocketUrl ?? this.xmppWebsocketUrl,
      transportType: transportType ?? this.transportType,
      maxReconnectAttempts: maxReconnectAttempts ?? this.maxReconnectAttempts,
      reconnectBaseDelaySec:
          reconnectBaseDelaySec ?? this.reconnectBaseDelaySec,
      connectionTimeoutSec: connectionTimeoutSec ?? this.connectionTimeoutSec,
      pingEnabled: pingEnabled ?? this.pingEnabled,
      pingIntervalSec: pingIntervalSec ?? this.pingIntervalSec,
      pingMinIntervalSec: pingMinIntervalSec ?? this.pingMinIntervalSec,
      pingMaxIntervalSec: pingMaxIntervalSec ?? this.pingMaxIntervalSec,
      pingTimeoutSec: pingTimeoutSec ?? this.pingTimeoutSec,
      lowPingTimeoutSec: lowPingTimeoutSec ?? this.lowPingTimeoutSec,
      postConnectivityChangePingDelaySec: postConnectivityChangePingDelaySec ??
          this.postConnectivityChangePingDelaySec,
      predictiveReconnectThresholdSec: predictiveReconnectThresholdSec ??
          this.predictiveReconnectThresholdSec,
      fastRecoveryPingTimeoutSec:
          fastRecoveryPingTimeoutSec ?? this.fastRecoveryPingTimeoutSec,
      fastRecoverySingleFailReconnect: fastRecoverySingleFailReconnect ??
          this.fastRecoverySingleFailReconnect,
      persistenceQueueMaxSize:
          persistenceQueueMaxSize ?? this.persistenceQueueMaxSize,
      enqueueTimeoutSec: enqueueTimeoutSec ?? this.enqueueTimeoutSec,
      flushPollIntervalMs: flushPollIntervalMs ?? this.flushPollIntervalMs,
      messagePreviewMaxLength:
          messagePreviewMaxLength ?? this.messagePreviewMaxLength,
      messageMaxLength: messageMaxLength ?? this.messageMaxLength,
      messageRetractLimitMin:
          messageRetractLimitMin ?? this.messageRetractLimitMin,
      messageSendTimeoutSec:
          messageSendTimeoutSec ?? this.messageSendTimeoutSec,
      maxMessageRetryCount: maxMessageRetryCount ?? this.maxMessageRetryCount,
      messageRetryExpireHours:
          messageRetryExpireHours ?? this.messageRetryExpireHours,
      autoAddToRosterOnChat:
          autoAddToRosterOnChat ?? this.autoAddToRosterOnChat,
      requestReceiptForChat:
          requestReceiptForChat ?? this.requestReceiptForChat,
      requestReceiptForGroupchat:
          requestReceiptForGroupchat ?? this.requestReceiptForGroupchat,
      autoSendReceipt: autoSendReceipt ?? this.autoSendReceipt,
      errorToastDurationMs: errorToastDurationMs ?? this.errorToastDurationMs,
      chatStateDebounceMs: chatStateDebounceMs ?? this.chatStateDebounceMs,
      defaultMessageLoadLimit:
          defaultMessageLoadLimit ?? this.defaultMessageLoadLimit,
      mamInitialSyncLimit: mamInitialSyncLimit ?? this.mamInitialSyncLimit,
      syncResponseWaitMs: syncResponseWaitMs ?? this.syncResponseWaitMs,
      mamBatchConcurrency: mamBatchConcurrency ?? this.mamBatchConcurrency,
      mamBatchDelayMs: mamBatchDelayMs ?? this.mamBatchDelayMs,
      mamMetadataTimeoutMs: mamMetadataTimeoutMs ?? this.mamMetadataTimeoutMs,
      mamPageSize: mamPageSize ?? this.mamPageSize,
      mamTimeoutSeconds: mamTimeoutSeconds ?? this.mamTimeoutSeconds,
      mamCatchupDays: mamCatchupDays ?? this.mamCatchupDays,
      mamCatchupMaxMessages: mamCatchupMaxMessages ?? this.mamCatchupMaxMessages,
      memberSyncExpiryDays: memberSyncExpiryDays ?? this.memberSyncExpiryDays,
      discoverAffiliatedGroups:
          discoverAffiliatedGroups ?? this.discoverAffiliatedGroups,
      fileUploadTimeoutSec: fileUploadTimeoutSec ?? this.fileUploadTimeoutSec,
      imMaxFileSizeMb: imMaxFileSizeMb ?? this.imMaxFileSizeMb,
      imMaxImageSizeMb: imMaxImageSizeMb ?? this.imMaxImageSizeMb,
      imMaxVideoSizeMb: imMaxVideoSizeMb ?? this.imMaxVideoSizeMb,
      imImageCompressionQuality:
          imImageCompressionQuality ?? this.imImageCompressionQuality,
      imThumbnailMaxSize: imThumbnailMaxSize ?? this.imThumbnailMaxSize,
      allowSelfSignedCert: allowSelfSignedCert ?? this.allowSelfSignedCert,
      enableImDebugFeatures:
          enableImDebugFeatures ?? this.enableImDebugFeatures,
      warnTotalLatencyMs: warnTotalLatencyMs ?? this.warnTotalLatencyMs,
      warnPersistLatencyMs: warnPersistLatencyMs ?? this.warnPersistLatencyMs,
      warnQueueDepth: warnQueueDepth ?? this.warnQueueDepth,
      warnErrorRate: warnErrorRate ?? this.warnErrorRate,
      conversationListMode: conversationListMode ?? this.conversationListMode,
      enableConsistencyValidation:
          enableConsistencyValidation ?? this.enableConsistencyValidation,
      consistencyValidationSampleRate:
          consistencyValidationSampleRate ?? this.consistencyValidationSampleRate,
    );
  }

  /// 导出为 JSON（用于调试）
  Map<String, dynamic> toJson() => {
    'xmpp': {
      'tcpUrl': xmppTcpUrl,
      'websocketUrl': xmppWebsocketUrl,
      'transportType': transportType.name,
      'note': 'domain/MUC/Upload 从用户 JID 动态获取 (ImSession)',
    },
    'connection': {
      'maxReconnectAttempts': maxReconnectAttempts,
      'reconnectBaseDelaySec': reconnectBaseDelaySec,
      'connectionTimeoutSec': connectionTimeoutSec,
    },
    'persistence': {
      'queueMaxSize': persistenceQueueMaxSize,
      'enqueueTimeoutSec': enqueueTimeoutSec,
      'flushPollIntervalMs': flushPollIntervalMs,
    },
    'message': {
      'previewMaxLength': messagePreviewMaxLength,
      'maxLength': messageMaxLength,
      'retractLimitMin': messageRetractLimitMin,
      'sendTimeoutSec': messageSendTimeoutSec,
      'maxRetryCount': maxMessageRetryCount,
      'retryExpireHours': messageRetryExpireHours,
    },
    'ui': {
      'errorToastDurationMs': errorToastDurationMs,
      'chatStateDebounceMs': chatStateDebounceMs,
      'defaultMessageLoadLimit': defaultMessageLoadLimit,
    },
    'dataSync': {
      'mamInitialSyncLimit': mamInitialSyncLimit,
      'syncResponseWaitMs': syncResponseWaitMs,
      'mamBatchConcurrency': mamBatchConcurrency,
      'mamBatchDelayMs': mamBatchDelayMs,
      'mamMetadataTimeoutMs': mamMetadataTimeoutMs,
      'mamPageSize': mamPageSize,
      'mamTimeoutSeconds': mamTimeoutSeconds,
      'mamCatchupDays': mamCatchupDays,
      'mamCatchupMaxMessages': mamCatchupMaxMessages,
      'memberSyncExpiryDays': memberSyncExpiryDays,
      'discoverAffiliatedGroups': discoverAffiliatedGroups,
    },
    'fileUpload': {
      'note': 'httpUploadDomain 从用户 JID 动态获取',
      'fileUploadTimeoutSec': fileUploadTimeoutSec,
      'imMaxFileSizeMb': imMaxFileSizeMb,
      'imMaxImageSizeMb': imMaxImageSizeMb,
      'imMaxVideoSizeMb': imMaxVideoSizeMb,
      'imImageCompressionQuality': imImageCompressionQuality,
      'imThumbnailMaxSize': imThumbnailMaxSize,
      'allowSelfSignedCert': allowSelfSignedCert,
    },
    'thresholds': {
      'warnTotalLatencyMs': warnTotalLatencyMs,
      'warnPersistLatencyMs': warnPersistLatencyMs,
      'warnQueueDepth': warnQueueDepth,
      'warnErrorRate': warnErrorRate,
    },
    'dataSource': {
      'conversationListMode': conversationListMode.name,
      'enableConsistencyValidation': enableConsistencyValidation,
      'consistencyValidationSampleRate': consistencyValidationSampleRate,
    },
  };
}

/// IM 配置 Provider
///
/// 根据环境自动选择配置，测试时可覆盖
final imConfigProvider = Provider<ImConfig>((ref) {
  return ImConfig.forCurrentEnvironment();
});
