# Change: UI 功能补全与优化

## Why

UI 层存在若干待完成功能和代码质量问题，影响用户体验和代码可维护性。

**来源:** `docs/work/2025.11.25 UI Backlog/README.md`

**问题清单:**
- LessonType 枚举重复定义（2处）
- Repository 接口缺失（User、Feedback）
- 部分页面硬编码中文（i18n 缺失）
- Sidebar 硬编码版本号/用户名
- PC端侧边栏未实现

## What Changes

### P1 紧急 (~3天)
- 统一 `LessonType` 枚举定义
- 新增 `UserRepository` 接口
- 新增 `FeedbackRepository` 接口

### P2 计划 (~5天)
- 作业页面草稿保存功能
- i18n 国际化补全
- Sidebar 动态数据
- Figma UI 对比验证 (43页)

### P3 未来 (~2天)
- PC端侧边栏 (NavigationRail)

## Impact

- **Affected specs**: `specs/ui/spec.md`
- **Affected code**:
  - `lib/features/home/`
  - `lib/features/workspace/`
  - `lib/shared/domain/repositories/`
  - `lib/app/navigation/`
- **工作量预估**: 10 天
- **Breaking changes**: 无
