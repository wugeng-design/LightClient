# IM 功能增强 - 前端任务

> 更新: 2026-01-09
> 范围: 纯前端
> 特点: 各功能互不依赖，可并行开发
> **状态: ✅ 已归档 (前端部分完成)**

---

## Phase 1: 文件选择器 (P1)
- [x] 图片预览功能
- [x] 视频预览功能
- [x] 多选支持
- [x] 文件类型过滤

## Phase 2: 消息显示优化 (P1)
- [x] 图片消息缩放查看
- [x] 视频消息首帧展示
- [x] 媒体消息加载优化

## Phase 3: 加密消息 (P2) - ⏸️ 等待后端
- [ ] 端到端加密支持
- [ ] 加密消息 UI 标识
- [ ] 密钥管理

> **Note**: 需要后端 ejabberd 启用 OMEMO (mod_pubsub + PEP)
> 前端已添加服务器能力检测面板，可验证后端支持情况

## Phase 4: 消息撤回 (P2)
- [x] 服务器撤回消息处理
- [x] 撤回消息 UI 展示
- [x] 撤回通知

## Phase 5: 测试
- [x] 文件选择器测试
- [x] 消息显示测试
- [ ] 加密消息测试 (等待后端)
- [x] 消息撤回测试

---

## Dependencies (非我方任务)

| 依赖项 | 负责方 | 状态 |
|--------|--------|------|
| 加密消息服务端 (OMEMO) | 后端 | ⏸️ 待规划 |
| 消息撤回服务端 | 后端 | ✅ 已完成 |

---

## 实现文件索引

### 文件选择器
- `lib/features/im_v2/presentation/widgets/input/attachment_picker.dart`
- `lib/features/im_v2/presentation/widgets/input/attachment_panel.dart`

### 消息显示
- `lib/features/im_v2/presentation/pages/media/image_preview_page.dart`
- `lib/features/im_v2/presentation/widgets/message_widgets/im_video_message_widget.dart`
- `lib/features/im_v2/presentation/widgets/business/message_bubbles/image_message_bubble.dart`

### 消息撤回
- `lib/features/im_v2/data/processors/message_processor.dart`
- `lib/features/im_v2/presentation/widgets/business/message_bubbles/retracted_message_bubble.dart`
- `lib/features/im_v2/domain/usecases/retract_message_usecase.dart`

### 服务器能力检测 (OMEMO 准备)
- `lib/features/im_v2/presentation/pages/debug/debug_server_capabilities_panel.dart`

---

## 归档检查

- [x] ✅ P1 功能任务已完成 (文件选择器 + 消息显示优化)
- [x] ✅ P2 消息撤回已完成
- [ ] ⏸️ P2 加密消息等待后端 OMEMO 支持
- [x] ✅ 归档日期: 2026-01-09
