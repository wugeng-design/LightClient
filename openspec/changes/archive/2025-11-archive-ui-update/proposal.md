# Archive: UI 全面重构 (2025-11)

> 归档说明: 此变更在 OpenSpec 引入前进行，后期整理归档

## Why

应用 UI 需要全面重构以匹配 Figma 设计稿，包括导航结构、页面布局、组件复用等。

## What Changed

### 范围
- 导航系统从 5 Tab 改为 4 Tab
- HomePage、WorkspacePage、ProfilePage 重写
- 共享组件统一（LessonCard、TeacherInfo 等）
- 数据流架构规划（Riverpod Provider 结构）

### 成果
- UI 架构规划文档
- Figma 页面索引（53 页）
- 技术债务登记（18 项）
- 重构路线图

## Impact

- **Affected specs**: `specs/ui/spec.md`
- **代码位置**: `lib/features/home/`, `lib/features/workspace/`, `lib/features/profile/`

## Status

**已归档** - 规划文档完成，部分任务已迁移到 `add-ui-features` 继续执行

---

**原始时间**: 2025-11-19
**归档时间**: 2025-12-01
**详细文档**: `reference/`
