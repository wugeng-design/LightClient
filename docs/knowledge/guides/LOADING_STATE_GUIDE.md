# 数据加载状态处理规范

> 统一的加载状态、错误处理和刷新行为规范

## 核心原则

1. **用户优先**: 保留旧数据，减少打断
2. **反馈及时**: 让用户知道发生了什么
3. **操作可达**: 总是提供恢复手段

---

## 页面级状态处理

### 状态矩阵

| 场景 | 处理方式 | 组件 |
|------|----------|------|
| 首次加载中 | 居中小转轮 | `CircularProgressIndicator` |
| 首次加载失败 | 全屏 Error State + 重试按钮 | `AppErrorWidget` |
| 首次加载成功但无数据 | Empty State | 自定义空状态组件 |
| 下拉刷新中 | RefreshIndicator 自带动画 | `RefreshIndicator` |
| 下拉刷新成功 | 更新数据 | - |
| 下拉刷新失败 + 有旧数据 | **保留旧数据 + Toast 提示** | `AppToast.error()` |
| 下拉刷新失败 + 无旧数据 | 全屏 Error State | `AppErrorWidget` |
| 事件驱动同步（IM 等） | **Banner 显示同步进度** | `ImConnectionBanner` |
| 连接断开/错误 | **"网络连接异常，点击重试"** | `ImConnectionBanner` |

### 实现模式

#### Provider 层

```dart
class MyNotifier extends StateNotifier<MyState> {
  /// 首次加载 - 设置 loading/error 状态
  Future<void> load() async {
    state = state.copyWith(status: Status.loading);
    try {
      final data = await repository.fetch();
      state = state.copyWith(status: Status.loaded, data: data);
    } catch (e) {
      state = state.copyWith(status: Status.error, error: e.toString());
    }
  }

  /// 下拉刷新 - 失败时保留旧数据，返回错误信息
  Future<String?> refresh() async {
    try {
      final data = await repository.fetch();
      state = state.copyWith(status: Status.loaded, data: data);
      return null; // 成功
    } catch (e) {
      // 有旧数据时，保留旧数据，返回错误让 UI 显示 Toast
      if (state.data.isNotEmpty) {
        return e.toString();
      }
      // 无旧数据时，设置 error 状态
      state = state.copyWith(status: Status.error, error: e.toString());
      return null;
    }
  }
}
```

#### UI 层

```dart
RefreshIndicator(
  onRefresh: () async {
    final error = await ref.read(myProvider.notifier).refresh();
    if (error != null && context.mounted) {
      final message = ErrorUtils.extractMessage(error, fallback: l10n.networkError);
      AppToast.error(context, message);
    }
  },
  child: ListView(...),
)
```

---

## 事件驱动同步场景

### 适用场景

当数据刷新是事件触发，且最终数据来自本地数据库流时（如 IM 会话列表），
无法明确判断"刷新成功"还是"刷新失败"，此时使用 Banner 显示同步进度更合适。

### 实现模式

```dart
// 页面结构
Scaffold(
  body: Column(
    children: [
      const ImConnectionBanner(), // Banner 显示同步状态
      Expanded(
        child: RefreshIndicator(
          onRefresh: () async {
            // 触发同步，不处理错误
            try {
              await coordinator.startSync();
            } catch (e) {
              // 静默处理，Banner 会自动隐藏进度
            }
            // 无论成功失败都刷新 UI（数据来自本地数据库）
            ref.invalidate(dataProvider);
          },
          child: ListView(...),
        ),
      ),
    ],
  ),
)
```

### Banner 实现（ImConnectionBanner）

```dart
/// 正常模式：仅在同步进行中显示简洁的进度提示
Widget _buildSyncProgressBanner(ImColorScheme colors) {
  final syncProgressAsync = ref.watch(syncProgressProvider);

  return syncProgressAsync.when(
    data: (progress) {
      if (!progress.isSyncing) {
        return const SizedBox.shrink(); // 非同步中隐藏
      }
      return Container(
        child: Row(
          children: [
            CircularProgressIndicator(...),
            Text('正在同步消息...'),
          ],
        ),
      );
    },
    loading: () => const SizedBox.shrink(),
    error: (_, __) => const SizedBox.shrink(),
  );
}
```

### 连接异常横幅（微信风格）

```dart
/// 断开/错误时显示可点击的错误横幅
Widget _buildUserFriendlyConnectionBanner(...) {
  // 连接中：显示进度
  if (connectionState.isConnecting) {
    return Row(children: [
      CircularProgressIndicator(...),
      Text('正在连接...'),
    ]);
  }

  // 断开/错误：显示可点击的错误横幅
  return GestureDetector(
    onTap: _triggerReconnect,
    child: Row(children: [
      Icon(Icons.wifi_off, color: colors.error),
      Text('网络连接异常，点击重试'),
      Icon(Icons.refresh, color: colors.error),
    ]),
  );
}
```

**设计原则**：
- 不显示技术错误信息（用户看不懂）
- 提供明确的操作指引（"点击重试"）
- 使用熟悉的图标（wifi_off + refresh）

---

## 局部组件状态处理

### 状态矩阵

| 场景 | 处理方式 |
|------|----------|
| 加载中 | 组件内小转轮或骨架屏 |
| 加载失败（可重试） | 组件内显示错误 + 重试按钮 |
| 加载失败（不可重试） | 组件内显示友好错误信息 |
| 加载成功但无数据 | 组件内 Empty State |

### 实现模式

```dart
Widget _buildLocalContent(AsyncValue<Data> async) {
  return async.when(
    loading: () => const SizedBox(
      height: 100,
      child: Center(child: CircularProgressIndicator()),
    ),
    error: (error, _) => _buildLocalError(error),
    data: (data) => data.isEmpty
        ? _buildLocalEmpty()
        : _buildDataList(data),
  );
}

Widget _buildLocalError(Object error) {
  final message = ErrorUtils.extractMessage(error, fallback: l10n.networkError);
  return Container(
    padding: const EdgeInsets.all(16),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.error_outline, color: theme.error, size: 32),
        const SizedBox(height: 8),
        Text(message, textAlign: TextAlign.center),
        const SizedBox(height: 8),
        if (canRetry)
          TextButton(
            onPressed: onRetry,
            child: Text(l10n.retry),
          ),
      ],
    ),
  );
}
```

---

## 错误消息处理

### 使用 ErrorUtils

```dart
import 'package:arise_edx/core/utils/error_utils.dart';

// 提取用户友好消息（Release 模式隐藏技术细节）
final message = ErrorUtils.extractMessage(error, fallback: l10n.networkError);

// 判断错误类型
if (ErrorUtils.isNetworkError(error)) {
  // 网络错误处理
}
if (ErrorUtils.isAuthError(error)) {
  // 认证错误处理（如跳转登录）
}
```

### Toast 提示

```dart
import 'package:arise_edx/shared/widgets/overlay/app_toast.dart';

// 有 context 时
AppToast.error(context, message);
AppToast.success(context, message);

// 无 context 时（如第三方库回调）
AppToast.globalError(message);
```

---

## AsyncValueBuilder 组件

### 基本用法

```dart
import 'package:arise_edx/shared/widgets/common/async_value_builder.dart';

// 最简用法
AsyncValueBuilder<List<Message>>(
  value: ref.watch(messagesProvider),
  builder: (messages) => MessageList(messages: messages),
)

// 带重试按钮
AsyncValueBuilder<UserProfile>(
  value: ref.watch(userProfileProvider),
  onRetry: () => ref.invalidate(userProfileProvider),
  builder: (profile) => ProfileCard(profile: profile),
)

// 自定义加载提示
AsyncValueBuilder<List<Course>>(
  value: ref.watch(coursesProvider),
  loadingMessage: '正在加载课程...',
  onRetry: () => ref.invalidate(coursesProvider),
  builder: (courses) => CourseGrid(courses: courses),
)
```

### 参数说明

| 参数 | 类型 | 说明 |
|------|------|------|
| `value` | `AsyncValue<T>` | 必填，数据源 |
| `builder` | `Widget Function(T)` | 必填，成功时的 UI |
| `onRetry` | `VoidCallback?` | 传入则显示重试按钮 |
| `loading` | `Widget?` | 自定义加载组件 |
| `errorBuilder` | `Widget Function(Object, StackTrace?)?` | 自定义错误 UI |
| `loadingMessage` | `String?` | 加载中提示文字 |
| `errorTitle` | `String?` | 错误标题 |
| `skipLoadingOnRefresh` | `bool` | 刷新时保留旧数据（默认 true） |

### Sliver 版本

在 `CustomScrollView` 中使用：

```dart
CustomScrollView(
  slivers: [
    SliverAsyncValueBuilder<List<Item>>(
      value: ref.watch(itemsProvider),
      onRetry: () => ref.invalidate(itemsProvider),
      builder: (items) => SliverList(
        delegate: SliverChildBuilderDelegate(
          (context, index) => ItemTile(item: items[index]),
          childCount: items.length,
        ),
      ),
    ),
  ],
)
```

---

## 检查清单

创建新页面时，确保：

- [ ] 首次加载有 Loading 状态
- [ ] 首次加载失败有 Error State + 重试按钮
- [ ] 空数据有 Empty State
- [ ] 下拉刷新使用 `RefreshIndicator`
- [ ] 下拉刷新失败时保留旧数据 + Toast
- [ ] 使用 `ErrorUtils.extractMessage()` 提取错误消息
- [ ] 局部组件错误不影响整页

---

## 相关文件

- `lib/core/utils/error_utils.dart` - 错误消息提取工具
- `lib/shared/widgets/overlay/app_toast.dart` - Toast 组件
- `lib/shared/widgets/common/loading_widget.dart` - 加载/错误/空状态组件
- `lib/shared/widgets/common/async_value_builder.dart` - AsyncValue 统一构建器
- `lib/features/im_v2/presentation/widgets/business/im_connection_banner.dart` - IM 连接状态横幅

---

**创建日期**: 2024-12-24
**最后更新**: 2024-12-26 (添加 AsyncValueBuilder 组件)
