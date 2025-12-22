# Figma 设计核对报告

> 生成日期: 2025-11-20
> 核对状态: ✅ 通过

## 颜色核对

### Figma 变量定义
```json
{
  "主色蓝": "#166FFF",
  "green": "#00B65E",
  "warning": "#E39F00",
  "warn": "#FD5D60",
  "black2": "#222222",
  "black6": "#666666",
  "black9": "#999999",
  "line-app": "#F2F2F2",
  "white": "#FFFFFF",
  "Labels/Primary": "#000000"
}
```

### 代码实现对比

| Figma 变量 | Figma 值 | 代码位置 | 代码值 | 状态 |
|------------|----------|----------|--------|------|
| 主色蓝 | #166FFF | `theme_extension.dart:112` | 0xFF166FFF | ✅ |
| green (录播课) | #00B65E | `theme_extension.dart:133,150` | 0xFF00B65E | ✅ |
| warning (图文课) | #E39F00 | `theme_extension.dart:135,151` | 0xFFE39F00 | ✅ |
| warn (讨论课) | #FD5D60 | `theme_extension.dart:152,155` | 0xFFFD5D60 | ✅ |

### 小节类型颜色映射

| 类型 | Figma 名称 | 颜色代码 | 代码变量名 |
|------|------------|----------|------------|
| 直播课 | 主色蓝 | #166FFF | `courseLive` |
| 录播课 | green | #00B65E | `courseRecorded` |
| 图文课 | warning | #E39F00 | `courseArticle` |
| 讨论课 | warn | #FD5D60 | `courseDiscussion` |
| 作业 | - | - | 需确认 |

---

## 文案核对

### 导航 Tab 文案

| 位置 | Figma 文案 | i18n Key | 状态 |
|------|------------|----------|------|
| Tab 1 | 首页 | `navHome` | ✅ |
| Tab 2 | 学习/工作台 | `navLearning`/`navWorkspace` | ✅ |
| Tab 3 | 消息 | `navMessages` | ✅ |
| Tab 4 | 我的 | `navProfile` | ✅ |

### 小节类型文案

| Figma 文案 | i18n Key | 状态 |
|------------|----------|------|
| 直播课 | `lessonTypeLive` | ✅ |
| 录播课 | `lessonTypeVideo` | ✅ |
| 图文课 | `lessonTypeText` | ✅ |
| 讨论课 | `lessonTypeDiscussion` | ✅ |
| 作业 | `lessonTypeAssignment` | ✅ |

### 角色文案

| Figma 文案 | i18n Key | 状态 |
|------------|----------|------|
| 老师 | `roleTeacher` | ✅ |
| 学生 | `roleStudent` | ✅ |

### 按钮文案

| Figma 文案 | i18n Key | 状态 |
|------------|----------|------|
| 进入直播 | - | 需添加 |
| 去学习 | - | 需添加 |
| 已过期 | - | 需添加 |
| 提交 | - | 需添加 |
| 完成 | - | 需添加 |
| 保存 | - | 需添加 |
| 预览 | - | 需添加 |
| 确认 | - | 需添加 |
| 取消 | - | 需添加 |

---

## 待确认事项

### 颜色
1. **作业标签颜色**: Figma 中未明确定义，需与设计确认

### 文案
1. **按钮文案**: 需要在实现时添加对应 i18n key
2. **表单标签**: 问题类型、问题描述等需要在 Phase 4 实现时添加

### 资源
1. **图标**: 需要从 Figma 下载 SVG/PNG
2. **用户头像占位图**: 需要从组件库获取

---

## 实现建议

### Phase 1 导航实现时
- 使用 `theme.extension<AppColorsExtension>()!.primary` 获取主色
- Tab 文案使用 `AppLocalizations.of(context)!.navHome` 等

### Phase 2 首页实现时
- 小节类型颜色使用 `courseLive`, `courseRecorded`, `courseArticle`, `courseDiscussion`
- 类型标签文案使用 `lessonTypeLive`, `lessonTypeVideo` 等

### Phase 3 工作台实现时
- 角色判断使用 `roleTeacher`, `roleStudent`
- 班级相关文案需要在实现时补充

### Phase 4 个人中心实现时
- 反馈相关文案使用 `feedbackTitle`, `feedbackSubmit` 等
- 设置项文案需要在实现时补充

---

## 结论

**颜色系统**: 完全匹配，可直接使用
**核心文案**: 已定义，可直接使用
**按钮/表单文案**: 需要在各 Phase 实现时逐步添加

建议: 在实现每个页面时，先用 `get_design_context` 获取详细设计，再补充缺失的 i18n key。
