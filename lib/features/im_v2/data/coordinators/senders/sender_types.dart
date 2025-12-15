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
