/// 渐进式显示配置
///
/// 定义 IM v2.6 渐进式显示策略的时间阈值
///
/// 设计原则：
/// - 本地数据优先：0.5秒内显示本地缓存数据，确保 UI 快速可用
/// - 远程数据补充：3秒内完成远程数据获取，渐进刷新
/// - 超时保护：避免无限等待，超时后使用占位符
///
/// 使用场景：
/// - 会话列表加载：立即显示本地会话，后台同步远程用户信息
/// - 群成员列表：立即显示 JID localPart，后台获取真实昵称
/// - 消息显示：立即显示消息内容，后台加载发送者头像
library;

/// 渐进式显示配置
class ProgressiveDisplayConfig {
  /// 本地数据显示阈值
  ///
  /// 超过此时间后，必须显示本地数据（即使不完整）
  /// 确保 UI 在 0.5秒内可用
  ///
  /// 适用场景：
  /// - 会话列表：显示本地会话 + JID localPart
  /// - 群成员：显示 localPart 作为临时昵称
  static const Duration localDataThreshold = Duration(milliseconds: 500);

  /// 远程数据完整阈值
  ///
  /// 超过此时间后，强制返回（即使远程数据未完全获取）
  /// 避免用户等待过久
  ///
  /// 适用场景：
  /// - 批量用户信息获取：3秒内完成，超时使用占位符
  /// - 群公告获取：3秒内完成，超时显示"加载失败"
  static const Duration remoteDataTimeout = Duration(seconds: 3);

  /// 批量请求最小间隔
  ///
  /// 防抖延迟，避免频繁触发批量请求
  /// 收集 100ms 内的所有请求后统一处理
  static const Duration batchDebounceDelay = Duration(milliseconds: 100);

  /// 批量请求大小
  ///
  /// 每批最多请求多少个用户信息
  /// 平衡网络性能和响应速度
  static const int batchSize = 50;

  /// 最大并发批次数
  ///
  /// 同时执行的批量请求数量
  /// 例如：100个用户 → 2批 → 最多同时请求2批，第3批等待
  static const int maxConcurrentBatches = 3;

  /// 缓存有效期
  ///
  /// 用户信息缓存多久后需要刷新
  /// Debug: 5分钟（便于测试）
  /// Release: 1小时（减少网络请求）
  static Duration get cacheValidDuration =>
      const bool.fromEnvironment('dart.vm.product')
          ? const Duration(hours: 1)
          : const Duration(minutes: 5);

  /// 是否启用占位符策略
  ///
  /// true: 使用 JID localPart 作为占位符
  /// false: 显示"加载中..."
  static const bool enablePlaceholder = true;

  /// 占位符格式
  ///
  /// 从 JID 提取占位符的策略
  static String getPlaceholder(String bareJid) {
    final atIndex = bareJid.indexOf('@');
    if (atIndex > 0) {
      return bareJid.substring(0, atIndex); // localPart
    }
    return bareJid;
  }

  /// 是否启用性能监控
  ///
  /// Debug 模式下自动启用
  static bool get enableMetrics => !const bool.fromEnvironment('dart.vm.product');

  /// 打印配置信息（Debug 用）
  static void printConfig() {
    if (!enableMetrics) return;

    // ignore: avoid_print
    print('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');
    // ignore: avoid_print
    print('📊 IM v2.6 渐进式显示配置');
    // ignore: avoid_print
    print('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');
    // ignore: avoid_print
    print('⏱️  本地数据阈值: ${localDataThreshold.inMilliseconds}ms');
    // ignore: avoid_print
    print('⏱️  远程数据超时: ${remoteDataTimeout.inSeconds}s');
    // ignore: avoid_print
    print('🔄 防抖延迟: ${batchDebounceDelay.inMilliseconds}ms');
    // ignore: avoid_print
    print('📦 批量大小: $batchSize');
    // ignore: avoid_print
    print('🔀 最大并发: $maxConcurrentBatches');
    // ignore: avoid_print
    print('💾 缓存有效期: ${cacheValidDuration.inMinutes}min');
    // ignore: avoid_print
    print('🏷️  占位符策略: ${enablePlaceholder ? "启用" : "禁用"}');
    // ignore: avoid_print
    print('📈 性能监控: ${enableMetrics ? "启用" : "禁用"}');
    // ignore: avoid_print
    print('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');
  }
}
