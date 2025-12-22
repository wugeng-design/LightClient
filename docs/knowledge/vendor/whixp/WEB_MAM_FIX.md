# Web端MAM修复说明

**日期**: 2025-11-13
**状态**: 已修复
**影响范围**: Web平台的MAM历史消息查询功能

## 🎯 问题背景

Web端MAM实现存在严重问题，导致无法正常查询历史消息。通过测试工具验证发现两个核心问题。

## ❌ 发现的问题

### 问题1: MAM查询XML格式错误

**文件**: `lib/features/im/data/datasources/xmpp_datasource_web.dart:1486-1530`

**错误内容**:
1. IQ type使用了`"get"`，应该是`"set"`
2. 缺少X-Data表单（`<x xmlns="jabber:x:data">`）
3. 缺少FORM_TYPE字段（必须包含`var="FORM_TYPE"`属性）
4. with参数使用了错误的格式（`<with>JID</with>`应该是X-Data field格式）
5. 混淆了RSM的before参数和MAM的end字段

**错误代码**:
```dart
// ❌ 错误
String queryXml = '<query xmlns="urn:xmpp:mam:2">';
if (withJid != null) {
  queryXml += '<with>$withJid</with>';  // 错误格式
}
queryXml += '<set xmlns="http://jabber.org/protocol/rsm">';
queryXml += '<max>$limit</max>';
if (before != null) {
  queryXml += '<before>$beforeStr</before>';  // 混淆了RSM和MAM参数
}
queryXml += '</set></query>';
final iqXml = '<iq type="get" id="$iqId">$queryXml</iq>';  // 错误的type
```

### 问题2: 错误理解MAM协议

**文件**: `lib/features/im/data/datasources/xmpp_datasource_web.dart:1545-1660`

**错误理解**:
- 代码在IQ响应中查找`<result>`元素来获取消息
- 但MAM 2.0协议中：
  1. IQ响应只是确认查询被接受（不包含消息）
  2. 历史消息通过独立的message stanza发送
  3. 每条消息包含`<result xmlns="urn:xmpp:mam:2">`
  4. 查询结束时发送包含`<fin>`的message stanza

**架构问题**:
- 缺少临时message handler来接收MAM消息
- message handler在`_setupMessageHandler()`中只监听`type='chat'`的消息，会过滤掉MAM消息

## ✅ 修复方案

### 修复1: 正确的MAM 2.0查询格式

**文件**: `xmpp_datasource_web.dart:1486-1530`

```dart
// ✅ 正确
// 构建X-Data表单
String xDataXml = '<x xmlns="jabber:x:data" type="submit">';

// FORM_TYPE字段（必须，且必须有var属性）
xDataXml += '<field var="FORM_TYPE" type="hidden">';
xDataXml += '<value>urn:xmpp:mam:2</value>';
xDataXml += '</field>';

// with字段（如果指定了withJid）
if (withJid != null && withJid.isNotEmpty) {
  xDataXml += '<field var="with">';
  xDataXml += '<value>$withJid</value>';
  xDataXml += '</field>';
}

// end字段（如果指定了before时间）- MAM的时间过滤参数
if (before != null) {
  final beforeStr = before.toUtc().toIso8601String();
  xDataXml += '<field var="end">';
  xDataXml += '<value>$beforeStr</value>';
  xDataXml += '</field>';
}

xDataXml += '</x>';

// 构建完整的query
String queryXml = '<query xmlns="urn:xmpp:mam:2">';
queryXml += xDataXml;
queryXml += '<set xmlns="http://jabber.org/protocol/rsm">';
queryXml += '<max>$limit</max>';
queryXml += '</set></query>';

// 注意：type必须是"set"
final iqXml = '<iq xmlns="jabber:client" type="set" id="$iqId">$queryXml</iq>';
```

### 修复2: 添加临时Message Handler接收MAM消息

**文件**: `xmpp_datasource_web.dart:1541-1606`

**核心逻辑**:
1. 在发送IQ查询前添加临时message handler
2. Handler不过滤type，接收所有message stanza
3. 检查message中是否包含`<result xmlns="urn:xmpp:mam:2">`
4. 解析每条MAM消息并添加到结果列表
5. 检测`<fin>`标记或达到limit时完成查询
6. 完成后移除临时handler

```dart
bool finReceived = false;
late JSFunction handlerRef;

// 添加临时message handler
handlerRef = ((JSObject stanza) {
  final element = stanza as Element;

  // 检查是否是MAM result
  final resultElements = element.getElementsByTagName('result'.toJS);
  if (resultElements.length > 0) {
    final xmlns = resultElement?.getAttribute('xmlns'.toJS)?.toDart;
    if (xmlns == 'urn:xmpp:mam:2' || xmlns == 'urn:xmpp:mam:1') {
      _parseMAMMessage(messageElement, forwardedElement, messages);

      // 检查是否达到limit
      if (!finReceived && messages.length >= limit) {
        finReceived = true;
        _completeMAMQuery(messages, limit, completer, connection, handlerRef);
      }
    }
  }

  // 检查fin标记
  final finElements = element.getElementsByTagName('fin'.toJS);
  if (finElements.length > 0 && !finReceived) {
    final xmlns = finElement?.getAttribute('xmlns'.toJS)?.toDart;
    if (xmlns == 'urn:xmpp:mam:2' || xmlns == 'urn:xmpp:mam:1') {
      final complete = finElement?.getAttribute('complete'.toJS)?.toDart == 'true';
      finReceived = true;
      _completeMAMQuery(messages, limit, completer, connection, handlerRef, complete: complete);
    }
  }

  return true.toJS;
}).toJS;

// 添加handler（不过滤type）
connection.addHandler(handlerRef, null, 'message'.toJS, null, null, null);
```

### 新增辅助方法

**文件**: `xmpp_datasource_web.dart:1672-1765`

1. **_parseMAMMessage()** - 解析单条MAM消息
   - 提取from、to、id、body等字段
   - 解析delay时间戳
   - 判断是否是自己发送的消息
   - 即使body为空也添加（支持OMEMO加密消息）

2. **_completeMAMQuery()** - 完成查询并清理
   - 移除临时message handler
   - 按时间排序消息
   - 判断hasMore状态
   - 完成completer

## 📊 修复对比

| 项目 | 修复前 | 修复后 |
|------|--------|--------|
| **IQ type** | ❌ `type="get"` | ✅ `type="set"` |
| **X-Data表单** | ❌ 缺失 | ✅ 完整的X-Data表单 |
| **FORM_TYPE** | ❌ 缺失 | ✅ `<field var="FORM_TYPE">` |
| **with参数** | ❌ `<with>JID</with>` | ✅ X-Data field格式 |
| **时间参数** | ❌ RSM的before | ✅ MAM的end字段 |
| **消息接收** | ❌ 从IQ响应解析 | ✅ 通过message handler接收 |
| **临时Handler** | ❌ 无 | ✅ 添加临时handler |
| **Handler清理** | ❌ 无 | ✅ 查询完成后移除 |
| **Fin检测** | ❌ 只在IQ中查找 | ✅ 在message stanza中检测 |
| **达到Limit** | ❌ 不处理 | ✅ 自动完成查询 |

## 🧪 测试验证

### 测试工具
创建了`test_mam_web_debug.html`测试工具，验证了：
- ✅ 正确的MAM 2.0 XML格式
- ✅ Message handler正确接收消息
- ✅ Fin标记检测
- ✅ 达到limit自动完成
- ✅ 支持OMEMO加密消息（空body）

### 测试结果
```
✅ 连接成功
✅ 发送MAM查询（正确格式）
✅ 收到10条消息（包含加密消息和普通文本）
✅ 查询自动完成（达到limit）
```

## 📝 相关文档

- [MAM_VERSION_DIFFERENCES.md](../../tools/xmpp_diagnostics/MAM_VERSION_DIFFERENCES.md) - MAM 1.0与2.0的差异
- [MAM_1.0_IMPLEMENTATION_GUIDE.md](../../tools/xmpp_diagnostics/MAM_1.0_IMPLEMENTATION_GUIDE.md) - MAM实现指南
- [WEB_MAM_TEST_GUIDE.md](../../tools/xmpp_diagnostics/WEB_MAM_TEST_GUIDE.md) - Web端测试指南
- [XEP-0313: Message Archive Management](https://xmpp.org/extensions/xep-0313.html) - XMPP官方规范
- [XEP-0004: Data Forms](https://xmpp.org/extensions/xep-0004.html) - X-Data表单规范

## 🔗 相关修复

- **Native端MAM修复**: [MAM_QUERY_FIX.md](./MAM_QUERY_FIX.md)
  - Native端通过创建`MamQueryHelper`绕过whixp库bug
  - Web端直接修复XML构建逻辑

## ✨ 关键要点

1. **MAM 2.0必须使用X-Data表单** - 不能使用简化格式
2. **FORM_TYPE字段必须包含var属性** - `var="FORM_TYPE"`是必需的
3. **IQ type必须是set** - MAM查询必须用set，不能用get
4. **消息通过message stanza发送** - 不在IQ响应中
5. **需要临时handler接收消息** - 查询完成后要清理
6. **支持fin和limit两种完成方式** - ejabberd可能不发fin

---

**最后更新**: 2025-11-13
**测试状态**: 待实际环境测试
**兼容性**: MAM 1.0和2.0
