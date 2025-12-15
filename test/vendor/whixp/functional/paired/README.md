# 配对测试脚本

用于测试 XMPP 消息收发的配对脚本。需要在两个终端分别运行发送端和接收端。

## 使用方法

### 消息测试

```bash
# 终端 1 - 先启动接收端
dart run_receiver.dart

# 终端 2 - 再启动发送端
dart run_sender.dart --type text    # 文本消息
dart run_sender.dart --type emoji   # Emoji和特殊字符
dart run_sender.dart --type large   # 大消息(10KB)
dart run_sender.dart --type image   # 图片URL (OOB)
dart run_sender.dart --type all     # 所有类型
```

### 在线状态测试

```bash
# 终端 1 - 先启动接收端
dart run_presence_receiver.dart

# 终端 2 - 再启动发送端
dart run_presence_sender.dart
```

## 消息类型说明

| 类型 | 说明 | 验证内容 |
|------|------|---------|
| `text` | 普通文本 | 内容完整性、消息ID |
| `emoji` | Emoji/中文/日文/特殊字符 | 编码正确性 |
| `large` | 10KB大消息 | 大数据传输 |
| `image` | 图片URL (XEP-0066 OOB) | OOB元素解析 |
| `all` | 以上全部 | 综合测试 |

## 参数说明

### run_receiver.dart

```
--timeout <秒>     等待超时时间 (默认: 60)
--count <数量>     期望接收的消息数量 (默认: 1)
--verbose          显示详细日志
```

### run_sender.dart

```
--type <类型>      消息类型 (默认: text)
--message <内容>   自定义消息内容
--delay <毫秒>     发送间隔 (默认: 1000)
```

## 测试流程

```
┌─────────────┐                    ┌─────────────┐
│  Receiver   │                    │   Sender    │
│  (test2)    │                    │   (test1)   │
└─────────────┘                    └─────────────┘
      │                                   │
      │  1. 连接服务器                     │
      │  2. 显示"等待消息..."              │
      │                                   │
      │ <─────────────────────────────────│ 3. 连接服务器
      │                                   │ 4. 发送消息
      │ <───── XMPP Message ──────────────│
      │                                   │
      │  5. 显示收到的消息                 │
      │  6. 验证内容                       │
      ▼                                   ▼
```
