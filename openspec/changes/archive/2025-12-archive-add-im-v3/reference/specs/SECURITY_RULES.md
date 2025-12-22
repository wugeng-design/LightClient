# 消息安全防护规则

> 从 im-v1 SECURITY_PROTECTION_SUMMARY.md 提取 (2025-11-25)

---

## 防护措施总览

| # | 防护 | 优先级 | 配置值 |
|---|------|--------|--------|
| 1 | 空消息验证 | P0 | - |
| 2 | 消息长度限制 | P0 | 5000字符 |
| 3 | 连接状态检查 | P0 | - |
| 4 | 发送频率限制 | P0 | 500ms间隔 |
| 5 | JID格式验证 | P1 | - |
| 6 | 文件上传安全 | P1 | 10MB, 27种类型 |
| 7 | 重复消息检测 | P2 | 10秒窗口 |
| 8 | 特殊字符处理 | P2 | 仅警告 |

---

## 配置常量

```dart
// 消息发送限制
const int kMaxMessageLength = 5000;       // 最大消息长度
const int kMinSendInterval = 500;         // 最小发送间隔(ms)
const int kDuplicateMessageWindow = 10;   // 重复检测窗口(秒)

// 文件上传限制
const int kMaxFileSize = 10 * 1024 * 1024; // 10MB

const List<String> kAllowedFileExtensions = [
  // 图片 (7)
  'jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp', 'svg',
  // 文档 (9)
  'pdf', 'doc', 'docx', 'xls', 'xlsx', 'ppt', 'pptx', 'txt', 'md',
  // 压缩 (5)
  'zip', 'rar', '7z', 'tar', 'gz',
  // 音视频 (6)
  'mp3', 'wav', 'mp4', 'mov', 'avi', 'mkv',
];
```

---

## 验证流程

```
用户点击发送
    ↓
【UI层】空消息检查 → return
    ↓
【Page层】trim + 空检查 → SnackBar
    ↓
【Provider层】
    ├→ 1. JID格式验证
    ├→ 2. 空消息验证
    ├→ 3. 长度限制验证 (>5000)
    ├→ 4. 连接状态检查
    ├→ 5. 发送频率限制 (<500ms)
    ├→ 6. 重复消息检测 (10秒内相同)
    └→ 7. 特殊字符检查 (仅日志)
    ↓
发送到XMPP服务器
```

---

## 详细规则

### 1. 空消息验证

**三层拦截**:
- UI层: `if (text.isEmpty) return;`
- Page层: `trimmedText.isEmpty` → SnackBar
- Provider层: `throw Exception('消息内容不能为空');`

### 2. 消息长度限制

```dart
if (trimmedBody.length > kMaxMessageLength) {
  throw Exception('消息长度超过限制（最多5000字符）');
}
```

### 3. 连接状态检查

```dart
if (!isConnected) {
  throw Exception('当前未连接到服务器，无法发送消息');
}
```

### 4. 发送频率限制

```dart
final interval = now.difference(_lastSendTime!).inMilliseconds;
if (interval < kMinSendInterval) {
  throw Exception('发送过于频繁，请稍后再试');
}
```

### 5. JID格式验证

**有效格式**:
- `user@domain` (Bare JID)
- `user@domain/resource` (Full JID)

**无效格式**:
- `userDomain` (缺少@)
- `user@` (缺少domain)
- `@domain` (缺少user)

### 6. 文件上传安全

```dart
String? _validateFile(PlatformFile file) {
  // 大小检查
  if (file.size > kMaxFileSize) {
    return '文件大小超过限制（${sizeMB}MB / 10MB）';
  }
  // 类型检查
  if (!kAllowedFileExtensions.contains(extension)) {
    return '不支持的文件类型：.$extension';
  }
  return null;
}
```

**禁止类型**: exe, bat, sh, apk, dll 等可执行文件

### 7. 重复消息检测

```dart
if (_recentMessages.containsKey(trimmedBody)) {
  final timeSince = now.difference(lastSentTime).inSeconds;
  if (timeSince < kDuplicateMessageWindow) {
    throw Exception('请勿重复发送相同消息（10秒内）');
  }
}
```

### 8. 特殊字符处理

**检测但不阻止**:
- XML特殊字符: `<`, `>`, `&`, `"`, `'`
- 控制字符 (除 Tab/LF/CR)

whixp 自动处理 XML 转义，无需手动处理。

---

## 错误提示

| 场景 | 提示文案 |
|------|----------|
| 空消息 | 消息内容不能为空 |
| 超长消息 | 消息长度超过限制（最多5000字符）|
| 未连接 | 当前未连接到服务器，无法发送消息 |
| 频率过高 | 发送过于频繁，请稍后再试 |
| JID无效 | 无效的JID格式 |
| 文件过大 | 文件大小超过限制（X.XX MB / 10MB）|
| 文件类型 | 不支持的文件类型：.xxx |
| 重复消息 | 请勿重复发送相同消息（10秒内）|

---

## 实现位置

| 文件 | 职责 |
|------|------|
| `im_provider.dart` | Provider层验证 + 配置常量 |
| `im_chat_detail_page.dart` | Page层空消息验证 |
| `message_input_widget.dart` | UI层验证 + 文件验证 |
