# Implementation Tasks

> **状态**: ✅ 已归档
> **归档时间**: 2025-12-01
>
> **已完成**: P1 全部, P2.1 草稿保存, P2.3 Sidebar 动态数据
> **暂缓**: i18n (项目使用自定义 Map 方案)
> **迁移**: P2.4 Figma 验证 → `ui-review`
> **二期**: P3 PC端侧边栏

---

## 1. P1 紧急 (~3天) ✅

### 1.1 LessonType 枚举统一
- [x] 1.1.1 删除 `lesson_card.dart:177` 中的重复定义
- [x] 1.1.2 统一使用 `domain/enums/lesson_type.dart` (添加 displayName, themeColorKey)
- [x] 1.1.3 更新所有引用 (lesson_type_tag.dart, home_page.dart, lesson_detail_page.dart)

### 1.2 Repository 接口补全
- [x] 1.2.1 创建 `UserRepository` 接口 (`shared/domain/repositories/`)
- [x] 1.2.2 创建 `UserRepositoryImpl` 实现 (Mock)
- [x] 1.2.3 创建 `FeedbackRepository` 接口
- [x] 1.2.4 创建 `FeedbackRepositoryImpl` 实现 (Mock)
- [x] 1.2.5 替换 `feedback_page.dart` 的 TODO，使用 FeedbackRepository

---

## 2. P2 计划 (~5天)

### 2.1 草稿保存功能
- [x] 2.1.1 设计草稿存储方案 (SharedPreferences)
- [x] 2.1.2 实现 `DraftService` (HomeworkDraft, save/load/clear)
- [x] 2.1.3 集成到 `create_homework_page.dart` (initState恢复, saveDraft保存, publish清除)
- [ ] 2.1.4 添加自动保存逻辑 (防抖) - 可选优化，暂不实现

### 2.2 i18n 国际化 - ⏸️ 暂缓
> **说明**: 项目使用自定义 Map 方案（非 ARB），已有 ~200+ 翻译。后续统一处理。
>
> **已扫描的硬编码位置** (排除 im_v1/im_v2):
> - `lib/app/splash_screen.dart` - '正在初始化...'
> - `lib/app/navigation/sidebar_navigation.dart` - '教育平台'
> - `lib/features/auth/` - 修改密码相关 (~15处)
> - `lib/features/home/lesson_detail_page.dart` - 课程标签 (~10处)
> - `lib/shared/widgets/media/` - 播放器/下载相关 (~20处)
> - `lib/shared/widgets/upload/` - 上传相关 (~5处)
> - `lib/core/error/codes/error_messages.dart` - 错误消息 (已有 Map)

- [ ] 2.2.1 扫描硬编码中文字符串
- [ ] 2.2.2 添加到 AppLocalizations Map
- [ ] 2.2.3 替换为 `AppLocalizations.of(context).xxx`
- [ ] 2.2.4 验证中英文切换

### 2.3 Sidebar 动态数据
- [x] 2.3.1 版本号从 `pubspec.yaml` 读取
- [x] 2.3.2 用户名从 `AuthSession` 读取
- [x] 2.3.3 移除硬编码值

### 2.4 Figma UI 验证
- [ ] 2.4.1 对比 53 页设计稿 (见 FIGMA_PAGE_INDEX.md, 2025-11-26 更新)
- [ ] 2.4.2 记录差异清单
- [ ] 2.4.3 修复关键差异

---

## 3. P3 未来 (~2天)

### 3.1 PC端侧边栏
- [ ] 3.1.1 实现 NavigationRail 组件
- [ ] 3.1.2 响应式切换逻辑 (≥840dp)
- [ ] 3.1.3 图标和标签适配
- [ ] 3.1.4 测试桌面端显示

---

## 不做/二期

| 任务 | 原因 |
|------|------|
| 班级总览页面 | App 二期 |
| 学员详情页面 | App 二期 |
| 直播SDK集成 | 暂不做 |
| 离线缓存 | 课程每次拉取 |
| 观看进度保存 | 二期处理 |

---

## 待沟通事项

### 后端 API
- [x] `/api/users/batch` - 批量查询用户信息 ✅ 已有
- [ ] `GET /api/users/:id` - 查询单个用户 - 待确认
- [ ] `PUT /api/users/me` - 更新当前用户信息 - 待确认
- [ ] FeedbackRepository API (问题反馈) - 待确认
- [ ] `/home` 问候语 API - 待确认

### 设计确认
- [ ] 空状态设计 - 待确认
- [ ] 骨架屏设计 - 待确认
- [ ] 错误状态设计 - 待确认
