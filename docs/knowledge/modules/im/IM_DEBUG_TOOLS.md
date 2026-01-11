# IM Debug 工具页面

> IM 模块专用调试工具，包含数据源对比和 API 测试功能

## 概览

IM Debug 工具页面提供以下功能：

| 功能 | 说明 | 入口 |
|------|------|------|
| **连接状态** | 查看当前 IM 连接状态和用户信息 | 页面顶部 |
| **生命周期监控** | 监控 IM 模块生命周期事件 | 生命周期面板 |
| **服务器能力检测** | 查询服务器支持的 XMPP 功能 | 服务器能力面板 |
| **Debug 设置** | 自动登录、数据库迁移等开关 | 设置卡片 |
| **数据源对比** | 对比 XMPP/Hybrid/API 三种数据源 | 调试工具 |
| **API 接口测试** | 测试 IM API 请求和响应 | 调试工具 |
| **数据清理** | 清理当前用户的 IM 数据 | 数据清理卡片 |

**入口路径**: 我的 → 设置 → IM Debug 工具

---

## 1. 数据源对比页面

### 功能描述

同时展示三种数据源的会话列表，用于对比数据差异：

- **XMPP**: 纯 XMPP 数据源（从 XMPP 服务器获取）
- **Hybrid**: ClassId + XMPP 混合数据源
- **API**: 全 API 增量数据源（从后端 API 获取）

### 页面结构

```
┌─────────────────────────────────────────────────────────────────┐
│ 数据源对比调试                                         [刷新]   │
├────────┬────────┬────────┬──────────┬───────────────────────────┤
│  XMPP  │  混合  │  API   │ 对比指标 │        Tab Bar            │
├────────┴────────┴────────┴──────────┴───────────────────────────┤
│                                                                 │
│  ┌─────────────────────────────────────────────────────────┐   │
│  │ 2024级计算机1班                              普通群 45人 │   │
│  │ ID:1 | 管理员                                           │   │
│  ├─────────────────────────────────────────────────────────┤   │
│  │ 项目讨论群                                   临时群 5人  │   │
│  │ ID:2 | 成员                                             │   │
│  └─────────────────────────────────────────────────────────┘   │
│                                                                 │
├─────────────────────────────────────────────────────────────────┤
│ XMPP: 12 | 混合: 12 | API: 12                        ✓ 一致    │
└─────────────────────────────────────────────────────────────────┘
```

### 对比指标面板

显示三个数据源的一致性分析：

- **概览**: 数据是否一致、发现的差异数量
- **对比表格**: 会话数、状态等指标
- **一致性问题列表**: 按类型分组显示差异

**问题类型**:

| 类型 | 说明 |
|------|------|
| `missing` | 某数据源缺少会话 |
| `extra` | 某数据源多出会话 |
| `nameMismatch` | 群名称不一致 |
| `memberCountMismatch` | 成员数不一致 |
| `roleMismatch` | 角色不一致 |
| `fieldMismatch` | 其他字段不一致 |

### 数据源模式保持

点击会话进入详情页时，会保持对应的数据源模式：

```dart
// 使用 ProviderScope 覆盖数据源模式
Navigator.push(
  context,
  MaterialPageRoute(
    builder: (_) => ProviderScope(
      overrides: [
        conversationListDataSourceModeProvider.overrideWithValue(mode),
      ],
      child: GroupDetailPage(...),
    ),
  ),
);
```

页面顶部会显示当前数据源模式指示条。

### 相关文件

| 文件 | 说明 |
|------|------|
| `data_source_comparison_page.dart` | 主页面（4个 Tab） |
| `comparison_models.dart` | 对比指标模型 |
| `comparison_data_source_providers.dart` | 隔离的数据源 Provider |
| `comparison_navigation.dart` | 带数据源模式的导航辅助 |
| `comparison_conversation_list_panel.dart` | 会话列表面板 |
| `comparison_metrics_panel.dart` | 对比指标面板 |

---

## 2. API 接口测试页面

### 功能描述

用于测试 IM 相关的 API 接口，支持：

- 获取会话列表并选择会话进行操作
- 对选中会话执行各种 API 操作
- 获取群成员列表并对成员执行操作
- JSON 格式化显示响应结果
- 请求历史记录保存和重放

### 页面结构

```
┌─────────────────────────────────────────────────────────────────┐
│ IM API 测试                                    [历史] [刷新]    │
├─────────────────────────────────────────────────────────────────┤
│ [获取会话列表]  状态: ✓ 12个会话                    [清空状态]  │
├────────────────────────┬────────────────────────────────────────┤
│ ② 会话列表             │ ③ 操作面板                             │
│ ┌────────────────────┐ │ ┌──────────────────────────────────────┐│
│ │ ○ 2024级计算机1班   │ │ │ 📌 2024级计算机1班 (id:1)           ││
│ │ ● 项目讨论群 ✓     │ │ │ ID: 1 | 普通群 | 45人               ││
│ │ ○ 临时群           │ │ │                                      ││
│ │                    │ │ │ ┌─ 全局操作 ───────────────────────┐ ││
│ │                    │ │ │ │ GET 获取会话  POST 创建群        │ ││
│ │                    │ │ │ └─────────────────────────────────┘ ││
│ │                    │ │ │ ┌─ 会话操作 ───────────────────────┐ ││
│ │                    │ │ │ │ GET 详情  GET 成员  PUT 更新     │ ││
│ │                    │ │ │ │ PUT 禁言  POST 添加  DELETE 解散 │ ││
│ │                    │ │ │ └─────────────────────────────────┘ ││
│ │                    │ │ │                                      ││
│ │                    │ │ │ ┌─ 参数设置 ───────────────────────┐ ││
│ │                    │ │ │ │ name: [_______________]          │ ││
│ │                    │ │ │ │            [执行 更新群信息]      │ ││
│ │                    │ │ │ └─────────────────────────────────┘ ││
│ └────────────────────┘ │ └──────────────────────────────────────┘│
├────────────────────────┴────────────────────────────────────────┤
│ ④ 成员列表（获取成员后显示）                        [取消选择]  │
│ ┌─────────────────────────────────────────────────────────────┐ │
│ │ [张老师]   [李明]    [王小华]   [赵六]    ...      [全部45人]│ │
│ │  群主      管理员     成员      成员                        │ │
│ └─────────────────────────────────────────────────────────────┘ │
├─────────────────────────────────────────────────────────────────┤
│ ⑤ 响应结果                                       [复制] [清空] │
│ ┌─────────────────────────────────────────────────────────────┐ │
│ │ ✓ 成功 | 200 | 189ms                                        │ │
│ │ ─────────────────────────────────────────────────────────── │ │
│ │ {                                                           │ │
│ │   "code": 0,                                                │ │
│ │   "msg": "获取成功",                                        │ │
│ │   "data": { ... }                                           │ │
│ │ }                                                           │ │
│ └─────────────────────────────────────────────────────────────┘ │
└─────────────────────────────────────────────────────────────────┘
```

### 支持的 API 操作

#### 全局操作（无需选择会话）

| 操作 | 方法 | 端点 | 参数 |
|------|------|------|------|
| 获取会话列表 | GET | /conversations | type?, communityId? |
| 通过JID获取 | GET | /conversations/by-jid/:jid | jid |
| 创建群组 | POST | /conversations | name, type?, communityId?, memberUserIds? |
| 获取社区详情 | GET | /communities/:id | id |

#### 会话级操作（需选择会话）

| 操作 | 方法 | 端点 | 参数 |
|------|------|------|------|
| 获取会话详情 | GET | /conversations/:id | - |
| 获取群成员 | GET | /conversations/:id/members | version?, page?, pageSize? |
| 更新群信息 | PUT | /conversations/:id | name?, avatar?, announcement? |
| 全员禁言 | PUT | /conversations/:id/mute-all | muteAll |
| 添加成员 | POST | /conversations/:id/members | userIds[] |
| 修改群内昵称 | PUT | /conversations/:id/my-nickname | nickname |
| 转让群主 | PUT | /conversations/:id/transfer | newOwnerUserId |
| 退出群 | POST | /conversations/:id/quit | - |
| 解散群 | DELETE | /conversations/:id | - |

#### 成员级操作（需选择成员）

| 操作 | 方法 | 端点 | 参数 |
|------|------|------|------|
| 移除成员 | DELETE | /conversations/:id/members/:userId | - |
| 设置成员角色 | PUT | /conversations/:id/members/:userId/role | role (0=成员, 1=管理员) |
| 禁言成员 | PUT | /conversations/:id/members/:userId/mute | muted, duration? |

### 交互流程

```
1. 获取会话
   └─ 点击「获取会话列表」→ 填充左侧会话列表
      │
2. 选择会话
   └─ 点击会话 → 右侧显示操作按钮 → 选择操作类型
      │
3. 执行操作
   └─ 填写参数 → 点击执行 → 查看响应结果
      │
4. 获取成员（可选）
   └─ 点击「获取成员」→ 显示成员列表
      │
5. 成员操作（可选）
   └─ 点击成员 → 选择成员操作 → 执行
```

### 请求历史

- 每次请求自动记录到历史
- 最多保存 50 条记录
- 支持查看详情和重放请求

**历史记录内容**:
- 时间戳
- 操作类型和端点
- 请求参数
- 响应状态码和内容
- 耗时

### 相关文件

| 文件 | 说明 |
|------|------|
| `im_api_test_page.dart` | 主页面 |
| `api_test_models.dart` | 模型定义（操作类型、参数、历史记录） |
| `api_test_service.dart` | API 服务和历史记录 Provider |
| `api_test_conversation_panel.dart` | 会话列表面板 |
| `api_test_operation_panel.dart` | 操作按钮和参数表单 |
| `api_test_member_panel.dart` | 成员列表面板 |
| `api_test_result_panel.dart` | JSON 响应结果面板 |
| `api_test_history_panel.dart` | 请求历史记录面板 |

---

## 3. 技术实现

### 数据源隔离

使用 `Provider.family` 创建隔离的数据源实例：

```dart
// 为每种数据源模式创建独立的 Provider
final xmppComparisonConversationsProvider =
    FutureProvider<List<ConversationDto>>((ref) async {
  final dataSource = ref.watch(
    comparisonDataSourceProvider(DataSourceMode.xmpp),
  );
  return dataSource.getConversations();
});
```

### ProviderScope 覆盖

导航时保持数据源模式：

```dart
class ComparisonNavigator {
  static Future<void> toGroupDetail(
    BuildContext context, {
    required String groupBareJid,
    required DataSourceMode mode,
  }) {
    return Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ProviderScope(
          overrides: [
            conversationListDataSourceModeProvider.overrideWithValue(mode),
          ],
          child: GroupDetailPage(groupBareJid: groupBareJid),
        ),
      ),
    );
  }
}
```

### API 测试服务

统一封装所有 API 调用：

```dart
class ApiTestService {
  Future<ApiTestResult> execute({
    required ApiOperation operation,
    Map<String, dynamic>? params,
    int? conversationId,
    int? userId,
  }) async {
    final stopwatch = Stopwatch()..start();
    // 执行请求...
    return ApiTestResult.success(
      statusCode: response.statusCode,
      response: _formatResponse(response.data),
      duration: stopwatch.elapsed,
    );
  }
}
```

### 请求历史状态管理

使用 Riverpod StateNotifier 管理历史记录：

```dart
final apiTestHistoryProvider =
    StateNotifierProvider<ApiTestHistoryNotifier, List<ApiRequestHistory>>(
  (ref) => ApiTestHistoryNotifier(),
);

class ApiTestHistoryNotifier extends StateNotifier<List<ApiRequestHistory>> {
  static const int maxHistoryCount = 50;

  void add(ApiRequestHistory history) {
    state = [history, ...state].take(maxHistoryCount).toList();
  }
}
```

---

## 4. 使用场景

### 数据源切换验证

1. 打开数据源对比页面
2. 切换不同 Tab 查看各数据源的会话列表
3. 查看对比指标，确认数据一致性
4. 点击问题会话进入详情，验证具体差异

### API 接口调试

1. 打开 API 接口测试页面
2. 获取会话列表
3. 选择目标会话
4. 选择要测试的操作
5. 填写参数并执行
6. 查看响应结果

### 群管理操作测试

1. 获取会话列表 → 选择群
2. 执行「获取成员」操作
3. 点击成员执行禁言/设置角色/移除操作
4. 验证操作结果

### 问题排查

1. 打开请求历史
2. 查看失败的请求详情
3. 分析错误原因
4. 修改参数后重放请求

---

## 5. 文件路径

```
lib/features/im_v2/presentation/pages/
├── im_debug_page_v2.dart              # Debug 工具主页面
└── debug/
    ├── data_source_comparison_page.dart
    ├── comparison_models.dart
    ├── comparison_data_source_providers.dart
    ├── comparison_navigation.dart
    ├── comparison_conversation_list_panel.dart
    ├── comparison_metrics_panel.dart
    ├── im_api_test_page.dart
    ├── api_test_models.dart
    ├── api_test_service.dart
    ├── api_test_conversation_panel.dart
    ├── api_test_operation_panel.dart
    ├── api_test_member_panel.dart
    ├── api_test_result_panel.dart
    └── api_test_history_panel.dart
```

---

## 相关文档

- [IM API 文档](/docs/knowledge/api/v2-im-api.md)
- [Debug Tools 使用指南](/docs/knowledge/guides/DEBUG_TOOLS_GUIDE.md)
- [JID 命名规范](/docs/knowledge/modules/im/JID_CONVENTION.md)

---

**最后更新**: 2026-01-11
