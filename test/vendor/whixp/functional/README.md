# whixp 功能测试套件

> XMPP 服务器功能测试，按功能模块拆分

## 目录结构

```
functional/
├── _shared/                    # 共享工具
│   └── test_utils.dart         # 颜色、日志、连接、配置
│
├── chat/                       # 📱 单聊 (1对1)
│   ├── test_send_text.dart     # 发送文本消息
│   ├── test_receive_text.dart  # 接收文本消息
│   ├── test_message_id.dart    # 消息ID验证
│   ├── test_emoji.dart         # Emoji和特殊字符
│   ├── test_large_message.dart # 大消息(10KB)
│   ├── test_image.dart         # 图片消息
│   ├── test_correction.dart    # 消息编辑/撤回 (XEP-0308)
│   ├── test_markers.dart       # 已读回执 (XEP-0333)
│   └── test_replies.dart       # 消息引用 (XEP-0461)
│
├── groupchat/                  # 👥 群聊 (MUC)
│   ├── room/                   # 房间管理
│   │   ├── test_join.dart      # 加入房间
│   │   └── test_leave.dart     # 离开房间
│   └── message/                # 群消息
│       ├── test_send_text.dart # 发送群消息
│       ├── test_receive_text.dart # 接收群消息
│       └── test_image.dart     # 群图片消息
│
├── connection/                 # 🔌 连接
│   ├── test_connect.dart       # 连接服务器
│   └── test_disconnect.dart    # 断开连接
│
├── roster/                     # 📇 联系人
│   ├── test_get.dart           # 获取联系人列表
│   ├── test_add.dart           # 添加联系人
│   └── test_remove.dart        # 删除联系人
│
├── presence/                   # 🟢 在线状态
│   ├── test_send.dart          # 发送状态
│   └── test_receive.dart       # 接收状态
│
├── discovery/                  # 🔍 服务发现
│   ├── test_disco_info.dart    # 查询服务器功能
│   └── test_disco_items.dart   # 查询子服务
│
└── upload/                     # 📤 文件上传 (XEP-0363)
    └── test_request_slot.dart  # 请求上传槽位
```

## 快速开始

### 运行单个测试

```bash
# 测试单聊发送文本
dart test/vendor/whixp/functional/chat/test_send_text.dart

# 测试图片消息
dart test/vendor/whixp/functional/chat/test_image.dart

# 测试加入群聊
dart test/vendor/whixp/functional/groupchat/room/test_join.dart
```

### 使用自定义配置

```bash
dart test/vendor/whixp/functional/chat/test_send_text.dart \
  --server 192.168.1.100 \
  --port 5222 \
  --domain example.com \
  --sender alice \
  --sender-password secret123 \
  --receiver bob \
  --receiver-password secret456
```

### 批量运行

```bash
# 运行所有单聊测试
for f in test/vendor/whixp/functional/chat/*.dart; do
  echo "=== Running $f ==="
  dart "$f"
done

# 运行所有测试
find test/vendor/whixp/functional -name "test_*.dart" -exec dart {} \;
```

## 配置参数

| 参数 | 默认值 | 说明 |
|------|--------|------|
| `--server` | 114.55.60.47 | XMPP服务器地址 |
| `--port` | 5222 | XMPP服务器端口 |
| `--domain` | 114.55.60.47 | XMPP域名 |
| `--sender` | test1 | 发送方用户名 |
| `--sender-password` | test1password | 发送方密码 |
| `--receiver` | test2 | 接收方用户名 |
| `--receiver-password` | test2password | 接收方密码 |
| `--muc-room` | testroom | MUC房间名 |
| `--muc-service` | conference.{domain} | MUC服务地址 |

## 测试覆盖

### 单聊功能 (chat/)

| 功能 | 测试文件 | XEP |
|------|----------|-----|
| 发送文本 | test_send_text.dart | RFC 6121 |
| 接收文本 | test_receive_text.dart | RFC 6121 |
| 消息ID | test_message_id.dart | RFC 6121 |
| Emoji | test_emoji.dart | - |
| 大消息 | test_large_message.dart | - |
| 图片消息 | test_image.dart | XEP-0066 (OOB) |
| 消息编辑/撤回 | test_correction.dart | XEP-0308 |
| 已读回执 | test_markers.dart | XEP-0333 |
| 消息引用 | test_replies.dart | XEP-0461 |

### 群聊功能 (groupchat/)

| 功能 | 测试文件 | XEP |
|------|----------|-----|
| 加入房间 | room/test_join.dart | XEP-0045 |
| 离开房间 | room/test_leave.dart | XEP-0045 |
| 发送群消息 | message/test_send_text.dart | XEP-0045 |
| 接收群消息 | message/test_receive_text.dart | XEP-0045 |
| 群图片 | message/test_image.dart | XEP-0045 + XEP-0066 |

### 基础功能

| 功能 | 测试文件 | 协议 |
|------|----------|------|
| 连接 | connection/test_connect.dart | RFC 6120 |
| 断开 | connection/test_disconnect.dart | RFC 6120 |
| 获取联系人 | roster/test_get.dart | RFC 6121 |
| 添加联系人 | roster/test_add.dart | RFC 6121 |
| 删除联系人 | roster/test_remove.dart | RFC 6121 |
| 发送状态 | presence/test_send.dart | RFC 6121 |
| 接收状态 | presence/test_receive.dart | RFC 6121 |

### 服务发现

| 功能 | 测试文件 | XEP |
|------|----------|-----|
| 功能查询 | discovery/test_disco_info.dart | XEP-0030 |
| 子服务查询 | discovery/test_disco_items.dart | XEP-0030 |
| 上传槽位 | upload/test_request_slot.dart | XEP-0363 |

## 添加新测试

1. 在对应目录创建 `test_xxx.dart`
2. 导入共享工具：
   ```dart
   import '../_shared/test_utils.dart';
   ```
3. 使用 `TestRunner` 运行测试：
   ```dart
   final runner = TestRunner('测试名称');

   await runner.runTest('测试用例', () async {
     // 测试代码
   });

   runner.printReport();
   ```

## 常见问题

### Q: 测试超时怎么办？

检查：
1. 服务器地址是否正确
2. 端口是否开放
3. 用户名密码是否正确

### Q: 群聊测试失败？

可能原因：
1. MUC服务未启用
2. 房间不存在或权限不足
3. 需要先加入房间才能发消息

### Q: 图片消息只发送URL？

实际图片上传需要：
1. 服务器启用 XEP-0363 HTTP Upload
2. 先请求上传槽位
3. PUT 上传文件
4. 发送 GET URL

## 相关文档

- [whixp 库](https://pub.dev/packages/whixp)
- [XEP 协议列表](https://xmpp.org/extensions/)
- [ejabberd 文档](https://docs.ejabberd.im/)
