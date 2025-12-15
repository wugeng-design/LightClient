/// Sender 共用类型定义
library;

import 'package:whixp/whixp.dart' show Stanza;

// 导出 Stanza 供使用者使用
export 'package:whixp/whixp.dart' show Stanza;

/// 发送 Stanza 的回调函数类型
///
/// 接受类型化的 Stanza 对象（Message, Presence, IQ），
/// 由 whixp 内部处理 XML 序列化
typedef SendStanzaCallback = Future<void> Function(Stanza stanza);

/// 连接可用性检查回调类型
///
/// 快速检查连接是否可用（不发网络请求）
/// 返回 true 表示连接可用
typedef IsConnectionAvailableCallback = bool Function();

/// 发送失败通知回调类型
///
/// 当发送失败时通知连接守护者
/// 守护者会决定是否触发重连
typedef NotifySendFailureCallback = void Function(Object error);
