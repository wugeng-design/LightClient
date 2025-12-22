# Archive: IM v1 - 基础即时通讯功能

> 归档说明: 此变更在 OpenSpec 引入前完成，后期整理归档

## Why

AriseEdx 教育平台需要即时通讯功能，支持师生、管理员之间的实时沟通。

## What Changes

### 基础架构
- 建立 Clean Architecture 三层架构 (Domain/Data/Presentation)
- 集成 whixp (Native) + Strophe.js (Web) 双平台 XMPP
- 集成 Drift 本地数据库

### 核心功能 (Phase 1-10)
- XMPP 连接管理 (连接/断开/重连)
- 一对一聊天消息收发
- 群组聊天 (XEP-0045 MUC)
- 联系人管理 (Roster)
- 在线状态 (Presence)
- 消息历史 (MAM - XEP-0313)
- 已读回执 (XEP-0333)
- 聊天状态 (XEP-0085 正在输入)
- 消息搜索 (本地+服务器)
- 消息回复/编辑/撤回

### 高级功能
- 文件上传 (XEP-0363)
- 文件缓存服务
- 错误通知机制
- 安全防护 (XSS/文件验证/EXIF剥离)

## Impact

- **代码量**: ~6,100 行
- **测试**: 501 个测试用例
- **Affected code**: `lib/features/im/`

## Completion

- **完成时间**: 2025-01 ~ 2025-11
- **状态**: ✅ 已完成，由 im_v2 继承

## Historical Documents

详细文档已归档至 `docs/journey/im-v1/`:
- `design/` - 设计文档 (18 files)
- `implementation/` - 实现记录 (17 files)
- `quality/` - 质量报告 (16 files)
- `research/` - 技术研究 (12 files)
