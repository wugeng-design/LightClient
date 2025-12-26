# Change: 系统账号识别

> 范围: 纯前端
> 优先级: P1
> 更新: 2025-12-26
> Track: C (IM功能)
> 设计: design.md

## Why

支持 IM 中的特殊账号类型识别和差异化展示，类似微信的：
- **服务通知** - 平台系统消息（订单通知、安全提醒）
- **公众号** - 官方公告、运营消息
- **文件传输助手** - 跨设备文件同步
- **机器人助手** - AI 客服、自动回复

这些账号需要在会话列表、聊天页面、联系人详情等场景有差异化的展示和交互逻辑。

## 技术方案

**数据来源**: XMPP Service Discovery (XEP-0030)

通过 disco#info 查询目标 JID 的 Identity，根据 category/type 判断账号类型：

| AccountType | disco category | disco type |
|-------------|----------------|------------|
| platform | automation | notification |
| announcement | pubsub | service |
| bot | client | bot |
| fileTransfer | automation | file-transfer |

**缓存策略**: 本地 Drift 数据库缓存，24 小时过期

## What Changes

### Phase 1: 基础设施

- AccountType 枚举定义
- disco#info 查询能力（依赖 whixp）
- 本地缓存表 (im_account_types)
- AccountTypeRepository 仓库层

### Phase 2: 数据模型集成

- ContactInfo 添加 accountType 字段
- Conversation 添加 accountType 字段
- 会话创建时触发 disco 查询

### Phase 3: UI 差异化

- 会话列表: 系统账号标识、自动置顶
- 聊天页面: 只读模式、功能限制
- 联系人详情: 差异化信息展示

### Phase 4: 具体账号类型

- 平台消息账号 (只读通知)
- 公告号 (关注/取关)
- 机器人助手 (快捷回复)
- 文件传输助手 (仅文件)

## Dependencies

### whixp 库 (需确认)

- [x] DiscoInformation 解析
- [x] Identity (category/type) 读取
- [ ] 主动发起 disco#info 查询 API

### 后端/运维

- [ ] XMPP 服务器为系统账号配置正确的 Identity
- [ ] 系统账号 JID 列表（可选，用于预加载）

## 验收标准

1. 能正确识别系统账号类型（disco#info 查询成功）
2. 会话列表显示系统账号标识（蓝色/橙色/绿色标签）
3. 平台消息和公告号聊天页面为只读模式
4. disco 查询结果正确缓存（24 小时有效）
5. 网络异常时降级到缓存或默认值

## Owner

- **负责人**: Daniel (前端)
