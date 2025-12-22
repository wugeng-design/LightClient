# 错误通知机制设计

> 创建时间: 2025-11-16
> 状态: 已实现
> 版本: 1.0.0

## 1. 功能概述

### 背景
IM 应用中会发生各种错误（网络中断、消息发送失败、认证过期等），需要统一的机制向用户展示友好的错误信息，并提供重试选项。

### 目标
- 提供结构化的错误信息
- 分离用户友好消息和技术详情
- 支持错误重试机制
- 统一错误处理流程
- 方便 UI 层展示

### 核心特性
- 类型安全的错误枚举
- 可重试标记
- 时间戳追踪
- Stream 广播机制
- 自动内存管理

## 2. 技术方案

### Domain 层 - 错误实体

```dart
/// 错误类型枚举
enum ImErrorType {
  connectionFailed,      // 连接失败
  authenticationFailed,  // 认证失败
  messageSendFailed,     // 消息发送失败
  messageDeliveryFailed, // 消息投递失败
  networkError,          // 网络错误
  serverError,           // 服务器错误
  permissionDenied,      // 权限被拒
  fileUploadFailed,      // 文件上传失败
  groupOperationFailed,  // 群组操作失败
  unknownError,          // 未知错误
}

/// 错误通知实体
class ImErrorNotification {
  final ImErrorType type;
  final String userMessage;      // 用户友好的消息
  final String? technicalDetails; // 技术详情（调试用）
  final DateTime timestamp;
  final bool canRetry;           // 是否可重试
  final String? relatedMessageId; // 相关消息ID
  final String? relatedJid;      // 相关联系人

  const ImErrorNotification({
    required this.type,
    required this.userMessage,
    this.technicalDetails,
    required this.timestamp,
    this.canRetry = false,
    this.relatedMessageId,
    this.relatedJid,
  });
}
```

### Presentation 层 - Provider

```dart
class ImNotifier extends StateNotifier<ImState> {
  // 错误通知流控制器
  final StreamController<ImErrorNotification> _errorNotificationController =
      StreamController<ImErrorNotification>.broadcast();

  // 对外暴露的流
  Stream<ImErrorNotification> get errorNotificationStream =>
      _errorNotificationController.stream;

  // 发送错误通知
  void _notifyError(ImErrorNotification notification) {
    _errorNotificationController.add(notification);
    Logger.error('⚠️ [Provider] 错误通知: ${notification.userMessage}');
  }

  // 清理资源
  @override
  void dispose() {
    _errorNotificationController.close();
    super.dispose();
  }
}
```

## 3. 错误类型说明

| 错误类型 | 用户消息示例 | 可重试 | 场景 |
|----------|-------------|--------|------|
| connectionFailed | "连接服务器失败，请检查网络" | ✅ | XMPP连接断开 |
| authenticationFailed | "登录失败，请检查账号密码" | ❌ | 密码错误 |
| messageSendFailed | "消息发送失败，请重试" | ✅ | 网络中断 |
| messageDeliveryFailed | "消息未送达" | ✅ | 对方离线 |
| networkError | "网络连接异常" | ✅ | DNS解析失败 |
| serverError | "服务器暂时不可用" | ✅ | 500错误 |
| permissionDenied | "您没有权限执行此操作" | ❌ | 群组权限 |
| fileUploadFailed | "文件上传失败" | ✅ | 存储服务异常 |
| groupOperationFailed | "群组操作失败" | ✅ | 踢人失败 |
| unknownError | "发生未知错误" | ❌ | 未处理异常 |

## 4. 使用场景

### 4.1 消息发送失败

```dart
Future<void> sendMessage(String to, String body) async {
  try {
    await _repository.sendMessage(to, body);
  } catch (e) {
    _notifyError(ImErrorNotification(
      type: ImErrorType.messageSendFailed,
      userMessage: '消息发送失败，请检查网络后重试',
      technicalDetails: e.toString(),
      timestamp: DateTime.now(),
      canRetry: true,
      relatedJid: to,
    ));
  }
}
```

### 4.2 连接失败

```dart
Future<void> connect(String jid, String password) async {
  try {
    await _repository.connect(jid, password);
  } on AuthenticationException catch (e) {
    _notifyError(ImErrorNotification(
      type: ImErrorType.authenticationFailed,
      userMessage: '登录失败，请检查账号密码',
      technicalDetails: e.message,
      timestamp: DateTime.now(),
      canRetry: false,
    ));
  } on NetworkException catch (e) {
    _notifyError(ImErrorNotification(
      type: ImErrorType.connectionFailed,
      userMessage: '连接服务器失败，请检查网络',
      technicalDetails: e.message,
      timestamp: DateTime.now(),
      canRetry: true,
    ));
  }
}
```

### 4.3 文件上传失败

```dart
Future<void> uploadFile(String filePath) async {
  try {
    await _repository.uploadFile(filePath);
  } catch (e) {
    _notifyError(ImErrorNotification(
      type: ImErrorType.fileUploadFailed,
      userMessage: '文件上传失败，请稍后重试',
      technicalDetails: e.toString(),
      timestamp: DateTime.now(),
      canRetry: true,
    ));
  }
}
```

## 5. UI 集成

### 5.1 监听错误流

```dart
class ImChatPage extends ConsumerStatefulWidget {
  @override
  _ImChatPageState createState() => _ImChatPageState();
}

class _ImChatPageState extends ConsumerState<ImChatPage> {
  StreamSubscription<ImErrorNotification>? _errorSubscription;

  @override
  void initState() {
    super.initState();
    _errorSubscription = ref
        .read(imProvider.notifier)
        .errorNotificationStream
        .listen(_handleError);
  }

  void _handleError(ImErrorNotification error) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(error.userMessage),
        backgroundColor: Colors.red,
        action: error.canRetry
            ? SnackBarAction(
                label: '重试',
                onPressed: _retry,
              )
            : null,
      ),
    );
  }

  @override
  void dispose() {
    _errorSubscription?.cancel();
    super.dispose();
  }
}
```

### 5.2 错误对话框

```dart
void _showErrorDialog(ImErrorNotification error) {
  showDialog(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('操作失败'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(error.userMessage),
          if (kDebugMode && error.technicalDetails != null)
            Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                error.technicalDetails!,
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ),
        ],
      ),
      actions: [
        if (error.canRetry)
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _retry();
            },
            child: Text('重试'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text('确定'),
        ),
      ],
    ),
  );
}
```

### 5.3 错误提示样式

```dart
Widget _buildErrorIndicator(ImErrorNotification error) {
  return Container(
    padding: EdgeInsets.all(8),
    decoration: BoxDecoration(
      color: Colors.red.withOpacity(0.1),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Row(
      children: [
        Icon(Icons.error_outline, color: Colors.red),
        SizedBox(width: 8),
        Expanded(child: Text(error.userMessage)),
        if (error.canRetry)
          IconButton(
            icon: Icon(Icons.refresh),
            onPressed: _retry,
          ),
      ],
    ),
  );
}
```

## 6. 最佳实践

### 6.1 错误消息编写

**好的示例：**
- "消息发送失败，请检查网络后重试"
- "登录失败，账号或密码错误"
- "文件过大，请选择小于 100MB 的文件"

**不好的示例：**
- "Error: NullPointerException"
- "XMPP Stream Error 503"
- "IOException: Connection reset"

### 6.2 重试策略

```dart
// 自动重试（带指数退避）
int retryCount = 0;
const maxRetries = 3;

while (retryCount < maxRetries) {
  try {
    await operation();
    break;
  } catch (e) {
    retryCount++;
    if (retryCount >= maxRetries) {
      _notifyError(...);
    } else {
      await Future.delayed(Duration(seconds: pow(2, retryCount)));
    }
  }
}
```

### 6.3 错误分类

```dart
ImErrorType _classifyError(Exception e) {
  if (e is SocketException) {
    return ImErrorType.networkError;
  } else if (e is TimeoutException) {
    return ImErrorType.connectionFailed;
  } else if (e is AuthException) {
    return ImErrorType.authenticationFailed;
  } else {
    return ImErrorType.unknownError;
  }
}
```

## 7. 测试

### 7.1 单元测试

```dart
test('should notify error on message send failure', () async {
  final notifier = ImNotifier(mockRepository);
  final errors = <ImErrorNotification>[];

  notifier.errorNotificationStream.listen(errors.add);

  when(mockRepository.sendMessage(any, any))
      .thenThrow(NetworkException('Timeout'));

  await notifier.sendMessage('jid', 'body');

  expect(errors.length, 1);
  expect(errors.first.type, ImErrorType.messageSendFailed);
  expect(errors.first.canRetry, true);
});
```

### 7.2 Widget 测试

```dart
testWidgets('should show snackbar on error', (tester) async {
  // 模拟错误通知
  final errorController = StreamController<ImErrorNotification>.broadcast();

  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        home: ImChatPage(),
      ),
    ),
  );

  errorController.add(ImErrorNotification(
    type: ImErrorType.messageSendFailed,
    userMessage: '发送失败',
    timestamp: DateTime.now(),
    canRetry: true,
  ));

  await tester.pump();

  expect(find.text('发送失败'), findsOneWidget);
  expect(find.text('重试'), findsOneWidget);
});
```

## 8. 监控与日志

### 错误日志

```dart
void _notifyError(ImErrorNotification notification) {
  _errorNotificationController.add(notification);

  Logger.error(
    '⚠️ [IM Error] ${notification.type}',
    error: {
      'userMessage': notification.userMessage,
      'technicalDetails': notification.technicalDetails,
      'canRetry': notification.canRetry,
      'relatedJid': notification.relatedJid,
    },
  );

  // 可选：上报到监控系统
  // Analytics.logError(notification);
}
```

## 9. 未来改进

- [ ] 添加错误历史记录
- [ ] 支持错误聚合（避免重复显示）
- [ ] 实现错误恢复建议
- [ ] 添加错误统计分析
- [ ] 支持多语言错误消息
- [ ] 实现错误自动恢复策略
