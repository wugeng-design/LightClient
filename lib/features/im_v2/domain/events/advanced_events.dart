part of 'im_event.dart';

// =============================================================================
// 高级功能事件（加密、通话、推送等）
// =============================================================================
//
// 使用场景:
// - EncryptionStateChanged: OMEMO端对端加密状态
// - DeviceListUpdated: 用户的加密设备列表
// - PushNotificationRegistered: 离线推送注册
// - AttentionReceived: 窗口抖动/强调请求
// - JingleSessionEvent: 音视频通话控制
// - RegistrationResult: 账号注册结果
// - DataFormReceived: 动态表单（服务器配置、房间设置等）
//
// OMEMO加密流程:
// 1. 首次聊天 → EncryptionStateChanged(keyExchangePending)
// 2. 密钥交换 → DeviceListUpdated + EncryptionStateChanged(keyExchangeCompleted)
// 3. 信任建立 → EncryptionStateChanged(trustEstablished)
// 4. 可以发送加密消息
//
// Jingle通话流程:
// 1. 发起通话 → JingleSessionEvent(sessionInitiate)
// 2. 对方响铃 → JingleSessionEvent(sessionInfo, info: 'ringing')
// 3. 对方接听 → JingleSessionEvent(sessionAccept)
// 4. ICE协商 → JingleSessionEvent(transportInfo)
// 5. 挂断 → JingleSessionEvent(sessionTerminate)
// =============================================================================

/// OMEMO encryption state changed (XEP-0384)
class EncryptionStateChanged extends IMEvent {
  final String userBareJid;
  final EncryptionState encryptionState;
  final int? deviceId;
  final String? errorMessage;
  final DateTime _timestamp;

  EncryptionStateChanged(
    this.userBareJid,
    this.encryptionState, {
    this.deviceId,
    this.errorMessage,
  }) : _timestamp = DateTime.now();

  @override
  DateTime get timestamp => _timestamp;

  @override
  String toString() =>
      'EncryptionStateChanged(userBareJid: $userBareJid, state: $encryptionState)';
}

/// Encryption states
enum EncryptionState {
  disabled,
  enabled,
  keyExchangePending,
  keyExchangeCompleted,
  trustEstablished,
  untrusted,
  error,
}

/// Device list updated (OMEMO XEP-0384)
class DeviceListUpdated extends IMEvent {
  final String userBareJid;
  final List<int> deviceIds;
  final DateTime _timestamp;

  DeviceListUpdated(this.userBareJid, this.deviceIds) : _timestamp = DateTime.now();

  @override
  DateTime get timestamp => _timestamp;

  @override
  String toString() =>
      'DeviceListUpdated(userBareJid: $userBareJid, devices: ${deviceIds.length})';
}

/// Push notification registered (XEP-0357)
class PushNotificationRegistered extends IMEvent {
  final String pushService;
  final String node;
  final bool success;
  final DateTime _timestamp;

  PushNotificationRegistered(this.pushService, this.node, this.success)
      : _timestamp = DateTime.now();

  @override
  DateTime get timestamp => _timestamp;

  @override
  String toString() =>
      'PushNotificationRegistered(service: $pushService, success: $success)';
}

/// Attention request received (XEP-0224)
class AttentionReceived extends IMEvent {
  final String fromJid;
  final DateTime _timestamp;

  AttentionReceived(this.fromJid) : _timestamp = DateTime.now();

  @override
  DateTime get timestamp => _timestamp;

  @override
  String toString() => 'AttentionReceived(from: $fromJid)';
}

/// Jingle session event (XEP-0166) - for audio/video calls
class JingleSessionEvent extends IMEvent {
  final String sessionId;
  final String peerJid;
  final JingleAction action;
  final String? contentType; // 'audio', 'video', 'file-transfer'
  final Map<String, dynamic>? sessionInfo;
  final DateTime _timestamp;

  JingleSessionEvent(
    this.sessionId,
    this.peerJid,
    this.action, {
    this.contentType,
    this.sessionInfo,
  }) : _timestamp = DateTime.now();

  @override
  DateTime get timestamp => _timestamp;

  @override
  String toString() =>
      'JingleSessionEvent(session: $sessionId, action: $action)';
}

/// Jingle actions
enum JingleAction {
  sessionInitiate, // Outgoing call request
  sessionAccept, // Call accepted
  sessionTerminate, // Call ended
  sessionInfo, // Ringing, hold, mute, etc.
  transportInfo, // ICE candidates
  contentAdd, // Add video to audio call
  contentRemove,
  contentModify,
}

/// Registration result (XEP-0077)
class RegistrationResult extends IMEvent {
  final bool success;
  final String? errorCode;
  final String? errorMessage;
  final Map<String, String>? requiredFields; // Fields server requires
  final DateTime _timestamp;

  RegistrationResult({
    required this.success,
    this.errorCode,
    this.errorMessage,
    this.requiredFields,
  }) : _timestamp = DateTime.now();

  @override
  DateTime get timestamp => _timestamp;

  @override
  String toString() =>
      'RegistrationResult(success: $success, error: $errorCode)';
}

/// Data form received (XEP-0004)
class DataFormReceived extends IMEvent {
  final String formType;
  final String? title;
  final String? instructions;
  final List<DataFormField> fields;
  final DateTime _timestamp;

  DataFormReceived(
    this.formType, {
    this.title,
    this.instructions,
    this.fields = const [],
  }) : _timestamp = DateTime.now();

  @override
  DateTime get timestamp => _timestamp;

  @override
  String toString() =>
      'DataFormReceived(type: $formType, fields: ${fields.length})';
}

/// Data form field (XEP-0004)
class DataFormField {
  final String varName;
  final String type; // 'text-single', 'text-multi', 'boolean', 'list-single'
  final String? label;
  final String? value;
  final List<String>? options;
  final bool required;

  const DataFormField({
    required this.varName,
    required this.type,
    this.label,
    this.value,
    this.options,
    this.required = false,
  });
}
