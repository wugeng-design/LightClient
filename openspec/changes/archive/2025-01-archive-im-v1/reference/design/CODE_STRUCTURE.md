# IM功能模块代码结构

> 本文档描述IM功能模块的代码组织结构
> **最后更新**: 2025-11-13（与代码同步）

## 目录结构

```
lib/features/im/
├── di/                                     # 依赖注入
│   └── im_dependency_injection.dart        # Riverpod Provider配置（包含UseCase Providers）⭐
│
├── utils/                                  # 工具类
│   └── certificate_analyzer.dart           # SSL证书分析工具
│
├── data/                                    # 数据层
│   ├── datasources/                        # 数据源
│   │   ├── xmpp_datasource.dart            # XMPP数据源接口
│   │   ├── xmpp_datasource_native.dart    # Mobile/Desktop实现（whixp）
│   │   ├── xmpp_datasource_web.dart       # Web实现（Strophe.js）
│   │   ├── xmpp_datasource_factory.dart   # 平台工厂
│   │   ├── xmpp_datasource_web_stub.dart  # Web stub
│   │   └── im_local_datasource.dart       # 本地数据源（Drift封装）
│   │
│   ├── database/                           # 本地数据库（Drift）
│   │   ├── app_database.dart              # 数据库主类
│   │   ├── app_database.g.dart            # 生成的数据库代码
│   │   ├── tables.dart                    # 表定义（Messages, Contacts, Conversations）
│   │   ├── database_connection.dart       # 连接管理（条件导入）
│   │   ├── database_connection_native.dart # Native连接
│   │   ├── database_connection_web.dart   # Web连接
│   │   ├── database_stub.dart             # Stub
│   │   ├── daos/                          # Data Access Objects
│   │   │   ├── messages_dao.dart          # 消息DAO
│   │   │   ├── contacts_dao.dart          # 联系人DAO
│   │   │   └── conversations_dao.dart     # 会话DAO
│   │   └── mappers/                       # 数据库映射器
│   │       └── drift_mappers.dart         # Drift模型↔领域实体映射
│   │
│   ├── models/                            # 数据模型
│   │   └── message_history_result.dart    # 消息历史查询结果模型
│   │
│   └── repositories/                      # Repository实现
│       └── im_repository_impl.dart        # IM Repository实现类
│
├── domain/                                 # 领域层
│   ├── entities/
│   │   ├── im_message.dart                # 消息实体
│   │   ├── im_contact.dart                # 联系人实体
│   │   └── im_presence.dart               # 在线状态实体
│   ├── repositories/
│   │   └── im_repository.dart             # Repository接口
│   ├── usecases/                          # 用例层（重构后新增）
│   │   ├── connect_xmpp_usecase.dart      # 连接用例
│   │   ├── send_message_usecase.dart      # 发送消息用例
│   │   ├── get_roster_usecase.dart        # 获取好友列表用例
│   │   ├── set_presence_usecase.dart      # 设置在线状态用例
│   │   ├── load_conversation_history_usecase.dart  # 加载对话历史用例 ⭐
│   │   ├── build_connection_url_usecase.dart      # 构建连接URL用例 ⭐
│   │   ├── sort_contacts_usecase.dart              # 排序联系人用例 ⭐
│   │   ├── process_mention_usecase.dart            # 处理@提及用例 ⭐
│   │   └── batch_message_operation_usecase.dart   # 批量消息操作用例 ⭐
│   └── utils/                             # 领域工具类（重构后新增）
│       └── message_format_parser.dart     # 消息格式解析器 ⭐（从presentation层移入）
│
└── presentation/                           # 展示层（重构重点）
    ├── state/                             # 状态定义（重构后新增）⭐
    │   ├── im_state.dart                  # 聚合状态
    │   ├── connection_state.dart          # 连接状态
    │   ├── message_state.dart             # 消息状态
    │   ├── contact_state.dart             # 联系人状态
    │   └── presence_state.dart            # 在线状态
    │
    ├── providers/                         # 状态管理
    │   └── im_provider.dart               # 单一Provider（~1518行，使用注释分组）
    │
    ├── pages/                             # 页面（13个页面）
    │   ├── im_chat_list_page.dart         # 聊天列表页面
    │   ├── im_chat_detail_page.dart       # 聊天详情页面（最复杂）
    │   ├── im_connect_page.dart           # 连接页面
    │   ├── im_contact_detail_page.dart    # 联系人详情
    │   ├── im_contact_search_page.dart    # 联系人搜索
    │   ├── im_search_page.dart            # 全局搜索
    │   ├── im_forward_target_page.dart    # 转发目标选择
    │   ├── im_subscription_requests_page.dart # 好友请求
    │   ├── im_server_info_page.dart       # 服务器信息
    │   ├── im_create_group_page.dart      # 创建群组
    │   ├── im_group_detail_page.dart      # 群组详情
    │   ├── im_group_members_page.dart     # 群组成员
    │   └── im_device_management_page.dart # 设备管理
    │
    ├── widgets/                           # Widget组件⭐
    │   ├── connection/
    │   │   └── connection_form_widget.dart    # 连接表单组件
    │   ├── contact/
    │   │   └── contact_list_item.dart         # 联系人列表项组件
    │   ├── message/
    │   │   └── message_input_widget.dart      # 消息输入组件
    │   ├── emoji_picker.dart                 # 表情选择器
    │   ├── mention_contact_picker.dart       # @提及选择器
    │   ├── message_text_renderer.dart        # 富文本渲染器
    │   ├── rich_text_message.dart            # 富文本消息组件
    │   ├── message_action_menu.dart          # 消息操作菜单
    │   ├── message_status_icon.dart          # 消息状态图标
    │   └── clickable_time_and_status.dart    # 可点击时间和状态
    │
    ├── mappers/                           # UI映射器
    │   └── message_mapper.dart             # ImMessage ↔ flutter_chat_core.Message
    │
    └── utils/                             # 工具类
        └── time_formatter.dart             # 时间格式化
```

## 重构后的改进

### 1. 状态分离 ✅
- **重构前**: 单一`ImState`包含所有状态
- **重构后**: 分离为`ConnectionState`、`MessageState`、`ContactState`、`PresenceState`
- **优势**: 状态更清晰，职责更明确

### 2. UseCase提取 ✅
- **重构前**: 业务逻辑分散在Provider和Page中
- **重构后**: 提取9个UseCase，封装业务逻辑
- **新增UseCase**:
  - `LoadConversationHistoryUseCase` - 加载对话历史
  - `BuildConnectionUrlUseCase` - 构建连接URL
  - `SortContactsUseCase` - 排序联系人
  - `ProcessMentionUseCase` - 处理@提及
  - `BatchMessageOperationUseCase` - 批量消息操作

### 3. Widget提取 ✅
- **重构前**: UI组件混在Page中
- **重构后**: 提取10个独立Widget组件
- **Widget列表**:
  - `ConnectionFormWidget` - 连接表单（包含JID、密码、高级选项）
  - `ContactListItem` - 联系人列表项（包含头像、名称、最后消息、未读数）
  - `MessageInputWidget` - 消息输入（包含表情、@提及、文件选择）
  - `EmojiPicker` - 表情选择器
  - `MentionContactPicker` - @提及选择器
  - `MessageTextRenderer` - 富文本渲染器
  - `RichTextMessage` - 富文本消息组件
  - `MessageActionMenu` - 消息操作菜单（复制、删除、转发）
  - `MessageStatusIcon` - 消息状态图标（发送中、已发送、已读）
  - `ClickableTimeAndStatus` - 可点击时间和状态

### 4. Page组织 ✅
- **页面数量**: 13个页面
- **主要页面**:
  - `im_chat_detail_page.dart` - 聊天详情页面（最复杂，包含消息显示、输入、操作）
  - `im_chat_list_page.dart` - 聊天列表页面（显示会话、未读数、草稿）
  - `im_connect_page.dart` - 连接页面（XMPP连接配置）
  - `im_contact_search_page.dart` - 联系人搜索
  - `im_subscription_requests_page.dart` - 好友请求管理
  - 其他辅助页面（群组、设备、服务器信息等）

### 5. 依赖注入统一 ✅
- **重构前**: UseCase在Page/Widget中直接创建
- **重构后**: 所有UseCase通过Provider管理
- **位置**: `di/im_dependency_injection.dart`
- **使用方式**: `ref.read(useCaseProvider)`

### 6. 依赖方向修复 ✅
- **修复**: `MessageFormatParser`从`presentation/utils/`移到`domain/utils/`
- **原因**: `ProcessMentionUseCase`（Domain层）不应该依赖Presentation层
- **结果**: 符合Clean Architecture原则

## 技术方案

- **Mobile/Desktop**: whixp (纯Dart XMPP库)
- **Web**: Strophe.js (JavaScript库，通过JS interop)
- **UI**: flutter_chat_ui
- **状态管理**: Riverpod（单一Provider + 分离State）
- **架构**: Clean Architecture（Domain → Data → Presentation）

## 实现状态

### ✅ 已完成

#### 数据层
- ✅ XMPP数据源实现（Web/Native）
- ✅ Repository层实现
- ✅ 数据库设计（Drift）
- ✅ 本地数据源封装

#### 领域层
- ✅ 实体定义（ImMessage, ImContact, ImPresence）
- ✅ Repository接口
- ✅ 9个UseCase（4个原有 + 5个新增）
- ✅ 消息格式解析器（MessageFormatParser）

#### 展示层
- ✅ 状态分离（5个State文件）
- ✅ 单一Provider（使用注释分组）
- ✅ 3个主要Page（已重构）
- ✅ 3个独立Widget（已提取）
- ✅ 依赖注入统一

### ⚠️ 待实现
- 好友请求UI
- 消息状态完整显示（已送达/已读回执）
- 消息搜索功能（数据库支持，UI未实现）

## 重构详情

详细重构信息请查看：
- [重构文档索引](../refactoring_v2_2025_01/00_README.md) ⭐
- [重构总结](../refactoring_v2_2025_01/00_SUMMARY.md)
- [上层组件重构](../refactoring_v2_2025_01/02_PHASE_UPPER_LAYER.md)

## 代码统计

### 文件数量
- **总代码文件**: 71个Dart文件
- **Data层**:
  - DataSource: 7个文件（接口、Native、Web、Factory、Stub、Local）
  - Database: 10个文件（主类、表定义、连接、DAOs、Mappers）
  - Repository: 1个文件
  - Models: 1个文件
- **Domain层**:
  - Entities: 3个文件
  - Repository接口: 1个文件
  - UseCases: 9个文件
  - Utils: 1个文件
- **Presentation层**:
  - State: 5个文件
  - Provider: 1个文件（im_provider.dart）
  - Pages: 13个文件（+ 2个web辅助文件）
  - Widgets: 10个文件
  - Mappers: 1个文件
  - Utils: 1个文件
- **DI**: 1个文件
- **Utils**: 1个文件（certificate_analyzer）

### 代码行数（约）
- **总代码量**: ~19,301行
- **im_provider.dart**: ~1,518行（单一Provider，使用注释分组）
- **主要Page**:
  - `im_chat_detail_page.dart`: 最复杂
  - `im_chat_list_page.dart`: 聊天列表
  - `im_connect_page.dart`: 连接配置

### 测试覆盖
- **单元测试**: 29个测试文件
  - DAO层: 3个测试（100%覆盖）
  - DataSource层: 1个测试
  - Domain层: 12个测试（Entities 3个, UseCases 9个）
  - Presentation层: 7个测试（State 4个, Mappers 2个, Utils 1个）
- **Widget测试**: 2个测试文件
- **集成测试**: 4个测试文件

## 技术栈

- **架构**: Clean Architecture（三层架构）
- **状态管理**: Riverpod（StateNotifier）
- **数据库**: Drift（SQLite/IndexedDB）
- **XMPP库**:
  - Native: whixp（Pure Dart XMPP客户端）
  - Web: Strophe.js（通过JS互操作）
- **UI组件**: flutter_chat_ui、flutter_chat_core
- **测试**: flutter_test、mockito、Patrol

## 关键特性

- ✅ **平台支持**: Native（Mobile/Desktop）和Web双平台
- ✅ **消息持久化**: Drift本地数据库，支持离线消息
- ✅ **乐观更新**: 发送消息立即显示，提升用户体验
- ✅ **历史消息**: MAM（XEP-0313）协议，分页加载历史
- ✅ **富文本**: 支持@提及、Emoji、链接识别
- ✅ **草稿功能**: 会话草稿自动保存
- ✅ **消息状态**: 发送中、已发送、已读状态显示
- ✅ **联系人管理**: Roster好友列表、在线状态
- ✅ **批量操作**: 消息批量删除、转发

---

**最后更新**: 2025-11-13
**维护者**: IM开发团队
