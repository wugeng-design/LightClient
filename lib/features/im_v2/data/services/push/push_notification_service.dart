import 'push_channel.dart';
import 'push_message.dart';

/// 推送通知服务抽象接口
///
/// 定义推送服务的通用接口，支持 FCM 和极光两种实现。
/// 通过此抽象层，业务代码无需关心具体的推送服务实现。
///
/// 使用示例:
/// ```dart
/// final pushService = ref.read(pushNotificationServiceProvider);
///
/// // 初始化
/// await pushService.initialize();
///
/// // 获取 Token
/// final token = await pushService.getToken();
///
/// // 监听消息
/// pushService.onMessage.listen((message) {
///   print('收到消息: ${message.title}');
/// });
///
/// // 绑定用户
/// await pushService.setAlias(userId);
/// ```
abstract class PushNotificationService {
  /// 当前推送通道
  PushChannel get channel;

  /// 初始化推送服务
  ///
  /// 应在应用启动时调用，完成以下操作：
  /// - 初始化 SDK
  /// - 请求通知权限
  /// - 注册设备
  Future<void> initialize();

  /// 获取推送 Token
  ///
  /// 返回设备的推送标识符：
  /// - FCM: FCM Registration Token
  /// - 极光: Registration ID
  Future<String?> getToken();

  /// Token 变更监听
  ///
  /// 当 Token 刷新时发出新值，应用需要将新 Token 上报服务端
  Stream<String> get onTokenRefresh;

  /// 前台消息监听
  ///
  /// 当应用在前台时收到推送消息，通过此 Stream 发出。
  /// 前台消息通常需要手动显示本地通知。
  Stream<PushMessage> get onMessage;

  /// 后台消息点击监听
  ///
  /// 用户点击通知栏的推送消息时，通过此 Stream 发出。
  /// 应用应根据消息内容进行页面跳转。
  Stream<PushMessage> get onMessageOpenedApp;

  /// 注册别名（用户ID绑定）
  ///
  /// 将设备与用户 ID 绑定，服务端可通过别名推送给特定用户。
  /// - FCM: 通过服务端 Token 映射实现
  /// - 极光: 直接调用 setAlias API
  Future<void> setAlias(String userId);

  /// 清除别名
  ///
  /// 解除设备与用户 ID 的绑定，通常在用户登出时调用
  Future<void> clearAlias();

  /// 设置标签
  ///
  /// 用于群发推送，可按标签筛选目标用户。
  /// - FCM: 通过 Topic 订阅实现
  /// - 极光: 直接调用 setTags API
  Future<void> setTags(List<String> tags);

  /// 清除所有标签
  Future<void> clearTags();

  /// 销毁服务
  ///
  /// 释放资源，关闭 Stream
  Future<void> dispose();
}
