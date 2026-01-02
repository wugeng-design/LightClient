# Spec: connection-resilience-ui

## Overview

断开重连时保持 UI 稳定，避免页面闪烁，提供清晰的连接状态反馈。

## ADDED Requirements

### Requirement: 断开时保持消息列表显示

当连接断开或 Stream 报错时，如果有缓存数据，系统 MUST 继续显示缓存数据而不是显示错误页面。

#### Scenario: 网络断开时保持显示

```gherkin
Given 用户正在查看聊天页面
And 页面显示 10 条消息
When 网络连接断开
And Stream 返回 error 状态
Then 页面继续显示原来的 10 条消息
And 顶部显示连接状态指示器 "连接中..."
And 不显示错误页面
```

#### Scenario: 网络恢复时无闪烁

```gherkin
Given 用户处于断开状态
And 页面显示缓存的消息
When 网络连接恢复
And Stream 返回新数据
Then 页面平滑过渡到新数据
And 无明显闪烁
And 隐藏连接状态指示器
```

#### Scenario: 首次加载失败

```gherkin
Given 用户打开聊天页面
And 没有缓存数据
When 加载失败 (网络错误)
Then 显示错误页面
And 提供重试按钮
```

### Requirement: 连接状态指示器

系统 MUST 在消息列表顶部显示轻量级的连接状态指示器。

#### Scenario: 显示重连进度

```gherkin
Given 连接断开
When 正在重连
Then 顶部显示 "正在重新连接..." 横幅
And 横幅有淡蓝色背景
And 不遮挡消息内容
```

#### Scenario: 重连失败

```gherkin
Given 重连尝试失败
When 达到最大重试次数
Then 顶部显示 "连接失败，点击重试" 横幅
And 横幅有淡红色背景
And 点击横幅触发手动重连
```

## Technical Notes

### AsyncValue 处理

```dart
Widget _buildNormalModeList(...) {
  final messagesAsync = ref.watch(conversationMessagesProvider(jid));

  return messagesAsync.when(
    data: (messages) => _buildMessageList(messages),

    loading: () {
      final cached = messagesAsync.valueOrNull;
      if (cached != null) {
        // 有缓存，继续显示 + 加载指示器
        return Stack(children: [
          _buildMessageList(cached),
          _ConnectionStatusBanner(status: ConnectionStatus.loading),
        ]);
      }
      return const LoadingIndicator();
    },

    error: (error, stack) {
      final cached = messagesAsync.valueOrNull;
      if (cached != null) {
        // 有缓存，继续显示 + 错误横幅
        return Stack(children: [
          _buildMessageList(cached),
          _ConnectionStatusBanner(
            status: ConnectionStatus.error,
            onRetry: () => ref.invalidate(conversationMessagesProvider(jid)),
          ),
        ]);
      }
      return ChatErrorState(error: error);
    },
  );
}
```

### 连接状态横幅

```dart
class _ConnectionStatusBanner extends StatelessWidget {
  final ConnectionStatus status;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: Container(
        padding: EdgeInsets.symmetric(vertical: 8, horizontal: 16),
        color: status == ConnectionStatus.error
            ? Colors.red.shade50
            : Colors.blue.shade50,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (status == ConnectionStatus.loading)
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            SizedBox(width: 8),
            Text(
              status == ConnectionStatus.error
                  ? '连接失败，点击重试'
                  : '正在重新连接...',
              style: TextStyle(fontSize: 14),
            ),
          ],
        ),
      ),
    );
  }
}
```
