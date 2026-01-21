/// XMPP 推送处理器 (XEP-0357)
///
/// 职责：
/// - 连接成功后注册 XMPP 推送
/// - 重连成功后重新注册推送
/// - 用户登出时注销 XMPP 推送
///
/// 设计说明：
/// - 直接调用 whixp Push 插件，不通过 XmppConnection 中转
/// - 只依赖 XmppConnection 的 isConnected 状态检查
/// - 遵循 ReceiptHandler 模式管理生命周期
///
/// 生命周期：
/// ```
/// 首次 connect() 成功后
///   └── start()  // 创建 Handler + 注册推送
///
/// 重连成功后（网络恢复、Token 刷新等）
///   └── reRegister()  // 重新注册推送（幂等操作）
///
/// shutdown()（用户主动登出）
///   ├── disablePush()  // 注销推送（在 XMPP 断开前）
///   └── dispose()
///
/// disconnect()（临时断开，如网络问题）
///   └── 不注销推送！用户仍需接收离线消息推送
/// ```
///
/// 使用示例：
/// ```dart
/// // 在 ImModuleManager 中创建
/// _xmppPushHandler = XmppPushHandler(
///   isConnected: () => _xmppConnection?.isConnected ?? false,
///   userBareJid: params.userBareJid,
///   deviceId: pushParams.deviceId,
///   platform: pushParams.platform,
///   token: pushParams.token,
/// );
///
/// // 连接成功后启动
/// _xmppPushHandler?.start();
///
/// // 断开前注销
/// await _xmppPushHandler?.disablePush();
/// _xmppPushHandler?.dispose();
/// ```
library;

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:whixp/whixp.dart' show Push, JabberID, Form, Field, FieldType, FormType;

import 'package:arise_edx/features/im_v2/core/logging/im_logger.dart';
import 'package:arise_edx/features/im_v2/core/utils/jid_helper.dart';

/// XMPP 推送参数
///
/// 用于传递推送注册所需的参数
class XmppPushParams {
  /// 设备唯一标识
  final String deviceId;

  /// 平台类型: android/ios/macos
  final String platform;

  /// 推送 Token
  final String token;

  const XmppPushParams({
    required this.deviceId,
    required this.platform,
    required this.token,
  });

  @override
  String toString() =>
      'XmppPushParams(deviceId: ${deviceId.substring(0, 8)}..., platform: $platform)';
}

/// XMPP 推送处理器
///
/// 管理 XMPP 推送注册的生命周期，直接使用 whixp Push 插件。
///
/// 安全特性：
/// - 构造时绑定 userBareJid，用于日志追踪和推送服务 JID 计算
/// - dispose 后不再处理，防止用户切换后的竞态问题
/// - 使用 _pushEnabled 标记防止重复注册/注销
class XmppPushHandler {
  /// 连接状态检查回调
  final bool Function() _isConnected;

  /// 当前绑定的用户 bare JID（用于日志标识和推送服务 JID 计算）
  final String _boundUserBareJid;

  // 推送参数
  final String _deviceId;
  final String _platform;
  final String _token;

  /// 是否已销毁
  bool _disposed = false;

  /// 推送是否已启用
  bool _pushEnabled = false;

  XmppPushHandler({
    required bool Function() isConnected,
    required String userBareJid,
    required String deviceId,
    required String platform,
    required String token,
  })  : _isConnected = isConnected,
        _boundUserBareJid = userBareJid,
        _deviceId = deviceId,
        _platform = platform,
        _token = token;

  /// 启动推送注册
  ///
  /// 在 XMPP 连接成功后调用（首次连接）
  Future<void> start() async {
    if (_disposed) {
      imLogError(
        '已销毁，无法启动 (user=$_boundUserBareJid)',
        tag: 'XmppPushHandler',
      );
      if (kDebugMode) {
        throw StateError('XmppPushHandler 已销毁，无法启动');
      }
      return;
    }

    if (_pushEnabled) {
      imLogWarn('推送已注册，跳过 (user=$_boundUserBareJid)', tag: 'XmppPushHandler');
      return;
    }

    await _enablePush();
  }

  /// 重新注册推送
  ///
  /// 在 XMPP 重连成功后调用，强制重新发送注册请求
  ///
  /// 为什么需要重新注册？
  /// - 重连后 XMPP session 是新的
  /// - 服务端可能已丢失之前的推送注册（与旧 session 关联）
  /// - XEP-0357 注册是幂等操作，重复注册是安全的
  Future<void> reRegister() async {
    if (_disposed) {
      imLogError(
        '已销毁，无法重新注册 (user=$_boundUserBareJid)',
        tag: 'XmppPushHandler',
      );
      return;
    }

    imLog('🔄 重连后重新注册推送 (user=$_boundUserBareJid)', tag: 'XmppPushHandler');

    // 重置状态，允许重新注册
    _pushEnabled = false;

    await _enablePush();
  }

  /// 注册推送（直接调用 whixp Push 插件）
  ///
  /// 发送 IQ 包到 ejabberd 注册推送：
  /// ```xml
  /// <iq type='set' id='...'>
  ///   <enable xmlns='urn:xmpp:push:0' jid='push.{domain}' node='{deviceId}'>
  ///     <x xmlns='jabber:x:data' type='submit'>
  ///       <field var='FORM_TYPE'><value>http://jabber.org/protocol/pubsub#publish-options</value></field>
  ///       <field var='platform'><value>ios</value></field>
  ///       <field var='region'><value>global</value></field>
  ///       <field var='token'><value>...</value></field>
  ///       <field var='user_jid'><value>user@domain.com</value></field>
  ///     </x>
  ///   </enable>
  /// </iq>
  /// ```
  ///
  /// **注意**：node 直接使用 deviceId，与业务 API 注册的 deviceId 保持一致
  Future<void> _enablePush() async {
    if (!_isConnected()) {
      imLogWarn(
        'XMPP 未连接，无法注册推送 (user=$_boundUserBareJid)',
        tag: 'XmppPushHandler',
      );
      return;
    }

    final pushServiceJid = JidHelper.getPushServiceJid(_boundUserBareJid);
    final node = _deviceId; // 与业务 API 的 deviceId 保持一致

    // 构建 payload Form (XEP-0004 Data Forms)
    final form = Form(type: FormType.submit, fields: [
      Field(
        variable: 'FORM_TYPE',
        type: FieldType.hidden,
        values: ['http://jabber.org/protocol/pubsub#publish-options'],
      ),
      Field(variable: 'platform', values: [_platform]),
      Field(variable: 'region', values: ['global']), // 目前统一使用 global
      Field(variable: 'token', values: [_token]),
      Field(variable: 'user_jid', values: [_boundUserBareJid]),
    ]);

    try {
      imLog(
        '🔔 注册推送\n'
        '   jid: $pushServiceJid\n'
        '   node: $node\n'
        '   platform: $_platform\n'
        '   token: ${_token.length > 20 ? '${_token.substring(0, 20)}...' : _token}\n'
        '   user_jid: $_boundUserBareJid',
        tag: 'XmppPushHandler',
      );

      final response = await Push.enableNotifications(
        JabberID(pushServiceJid),
        node: node,
        payload: form,
      );

      // 检查服务端响应（response 是 String 类型）
      // 如果返回 'error' 或包含 'error'，表示注册失败
      if (response == 'error' || (response is String && response.toLowerCase().contains('error'))) {
        imLogWarn(
          '⚠️ 推送注册失败（服务端返回错误）(user=$_boundUserBareJid)',
          tag: 'XmppPushHandler',
        );
        // 不设置 _pushEnabled，允许后续重试
        return;
      }

      _pushEnabled = true;
      imLogSuccess('✅ 推送注册成功 (user=$_boundUserBareJid)', tag: 'XmppPushHandler');
    } catch (e, stackTrace) {
      imLogError(
        '❌ 推送注册失败 (user=$_boundUserBareJid)',
        tag: 'XmppPushHandler',
        error: e,
        stackTrace: stackTrace,
      );
    }
  }

  /// 注销推送（直接调用 whixp Push 插件）
  ///
  /// 发送 IQ 包到 ejabberd 注销推送：
  /// ```xml
  /// <iq type='set' id='...'>
  ///   <disable xmlns='urn:xmpp:push:0' jid='push.{domain}' node='{deviceId}'/>
  /// </iq>
  /// ```
  ///
  /// **重要**：
  /// - 只在用户主动登出时调用（shutdown），不在临时断开时调用（disconnect）
  /// - 必须在 XMPP 连接断开前调用，否则无法发送 disable IQ
  Future<void> disablePush() async {
    if (_disposed) {
      imLogWarn(
        '已销毁，跳过注销 (user=$_boundUserBareJid)',
        tag: 'XmppPushHandler',
      );
      return;
    }

    if (!_pushEnabled) {
      imLog('推送未注册，跳过注销 (user=$_boundUserBareJid)', tag: 'XmppPushHandler');
      return;
    }

    if (!_isConnected()) {
      imLogWarn(
        'XMPP 未连接，无法注销推送 (user=$_boundUserBareJid)',
        tag: 'XmppPushHandler',
      );
      _pushEnabled = false; // 重置状态
      return;
    }

    final pushServiceJid = JidHelper.getPushServiceJid(_boundUserBareJid);
    final node = _deviceId; // 与业务 API 的 deviceId 保持一致

    // 注销推送使用 fire-and-forget 模式，不阻塞用户注销流程
    // 只需确保 IQ 发送出去即可，不等待服务端响应
    imLog(
      '🔕 注销推送 (fire-and-forget)\n'
      '   jid: $pushServiceJid\n'
      '   node: $node\n'
      '   (user=$_boundUserBareJid)',
      tag: 'XmppPushHandler',
    );

    try {
      // 不等待响应，直接发送
      // ignore: unawaited_futures
      Push.disableNotifications(
        JabberID(pushServiceJid),
        node: node,
      );
      _pushEnabled = false;
      imLog('✅ 推送注销已发送 (user=$_boundUserBareJid)', tag: 'XmppPushHandler');
    } catch (e) {
      // 发送失败也不阻塞，仅记录日志
      imLogWarn('推送注销发送失败: $e (user=$_boundUserBareJid)', tag: 'XmppPushHandler');
      _pushEnabled = false;
    }
  }

  /// 销毁处理器
  ///
  /// 在用户登出或模块关闭时调用
  void dispose() {
    if (_disposed) {
      imLogWarn('重复销毁 (user=$_boundUserBareJid)', tag: 'XmppPushHandler');
      return;
    }

    _disposed = true;
    _pushEnabled = false;
    imLog('已销毁 (user=$_boundUserBareJid)', tag: 'XmppPushHandler');
  }

  /// 是否已启用推送
  bool get isPushEnabled => _pushEnabled;

  /// 是否已销毁
  bool get isDisposed => _disposed;
}
