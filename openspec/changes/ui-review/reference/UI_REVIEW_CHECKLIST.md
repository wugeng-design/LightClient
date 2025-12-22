# UI 走查计划

> 创建时间: 2025-11-26
> 目标: 全面检查所有页面的 UI、代码、功能、性能

---

## 📋 检查维度

### 1. UI 检查 (对照 Figma)
| 检查项 | 说明 |
|--------|------|
| 布局还原 | 间距、对齐、尺寸是否与设计稿一致 |
| 颜色准确 | 使用 AppThemeExtension 定义的颜色 |
| 字体规范 | 使用 AppTypography 定义的样式 |
| 图标资源 | 使用正确的图标，尺寸正确 |
| 空状态 | 无数据时的展示 |
| 加载状态 | Loading 指示器 |
| 错误状态 | 错误提示展示 |
| 暗色模式 | Dark theme 适配 |
| 响应式 | 840dp 断点适配 |

### 2. 代码检查
| 检查项 | 说明 |
|--------|------|
| i18n | 所有文本使用 AppLocalizations |
| Theme | 颜色使用 AppThemeExtension |
| 硬编码 | 无魔法数字、硬编码字符串 |
| 文件行数 | 单文件 < 300 行 |
| 命名规范 | 遵循项目命名规范 |
| 依赖方向 | Clean Architecture 层级正确 |
| Provider | 正确使用 Riverpod |
| 内存泄漏 | dispose 正确释放资源 |

### 3. 功能检查
| 检查项 | 说明 |
|--------|------|
| 用户流程 | 核心流程是否通畅 |
| 边界情况 | 空数据、极端数据处理 |
| 错误处理 | 网络错误、业务错误 |
| 导航 | 页面跳转、返回逻辑 |
| 状态保持 | 页面状态恢复 |
| 输入验证 | 表单验证规则 |

### 4. 性能检查
| 检查项 | 说明 |
|--------|------|
| 列表性能 | ListView.builder 使用 |
| 图片加载 | CachedNetworkImage 使用 |
| 重建优化 | 不必要的 Widget 重建 |
| 懒加载 | 按需加载数据 |
| 内存占用 | 大图片、长列表处理 |

---

## 🎯 页面分组与优先级

### P0 - 核心流程页面 (必须完美)

| 模块 | 页面 | Figma | 代码文件 |
|------|------|-------|----------|
| 闪屏 | 启动页 | 1442:10158 ✅ | splash_screen.dart ✅ |
| 登录 | 登录页 | 973:14714 | login_page.dart |
| 首页 | 首页 | 1156:8538 | home_page.dart |
| 消息 | 消息列表 | 1167:14520 | messages_page.dart |
| 个人 | 我的 | 1282:10228 | profile_page.dart |

### P1 - 主要功能页面

| 模块 | 页面 | Figma | 代码文件 |
|------|------|-------|----------|
| 课程 | 课程详情 | 1295:13494 | course_detail_page.dart |
| 课程 | 小节详情 | 1167:13109 | lesson_detail_page.dart |
| 工作台 | 工作台主页 | 1294:12150 | workspace_page.dart |
| 工作台 | 课程列表 | 1167:14152 | course_list_page.dart |
| 工作台 | 作业列表 | - | homework_list_page.dart |
| 工作台 | 新建作业 | 1295:13868 | create_homework_page.dart |
| 个人 | 个人信息 | 1282:10283 | edit_profile_page.dart |

### P2 - 次要功能页面

| 模块 | 页面 | Figma | 代码文件 |
|------|------|-------|----------|
| 登录 | 重置密码 | 973:14781 | reset_password_page.dart |
| 登录 | 修改密码 | 1282:10302 | change_password_page.dart |
| 个人 | 问题反馈 | 1282:10322 | feedback_page.dart |
| 个人 | 关于我们 | - | about_page.dart |

### P3 - IM 模块 (独立走查)

| 页面 | 说明 | 代码文件 |
|------|------|----------|
| 会话列表 | im_v1 | im_chat_list_page.dart |
| 聊天详情 | im_v1 | im_chat_detail_page.dart |
| 联系人详情 | im_v1 | im_contact_detail_page.dart |
| 群组详情 | im_v1 | im_group_detail_page.dart |
| 会话列表 v2 | im_v2 | conversation_list_page.dart |
| ... | (共 15+ 页面) | |

---

## 📝 走查记录模板

### 页面: [页面名称]
- **文件**: `path/to/page.dart`
- **Figma**: [链接]
- **走查日期**: YYYY-MM-DD

#### UI 检查
- [ ] 布局还原
- [ ] 颜色准确
- [ ] 字体规范
- [ ] 图标资源
- [ ] 空状态
- [ ] 加载状态
- [ ] 错误状态
- [ ] 暗色模式
- [ ] 响应式

#### 代码检查
- [ ] i18n
- [ ] Theme
- [ ] 无硬编码
- [ ] 文件行数 < 300
- [ ] 命名规范
- [ ] 依赖方向
- [ ] Provider 使用
- [ ] 内存泄漏

#### 功能检查
- [ ] 用户流程
- [ ] 边界情况
- [ ] 错误处理
- [ ] 导航逻辑
- [ ] 状态保持
- [ ] 输入验证

#### 性能检查
- [ ] 列表性能
- [ ] 图片加载
- [ ] 重建优化
- [ ] 懒加载

#### 发现问题
| 问题描述 | 优先级 | 状态 |
|----------|--------|------|
| | | |

---

## 🚀 执行计划

### Sprint 1: P0 核心页面 (预计 2h)
1. [ ] splash_screen.dart ✅ (已完成)
2. [ ] login_page.dart
3. [ ] home_page.dart
4. [ ] messages_page.dart
5. [ ] profile_page.dart

### Sprint 2: P1 主要功能 (预计 3h)
1. [ ] course_detail_page.dart
2. [ ] lesson_detail_page.dart (含作业详情)
3. [ ] workspace_page.dart
4. [ ] course_list_page.dart
5. [ ] homework_list_page.dart
6. [ ] create_homework_page.dart
7. [ ] edit_profile_page.dart

### Sprint 3: P2 次要功能 (预计 1h)
1. [ ] reset_password_page.dart
2. [ ] change_password_page.dart
3. [ ] feedback_page.dart
4. [ ] about_page.dart

### Sprint 4: P3 IM 模块 (单独计划)
- IM 模块有独立的走查计划
- 参考 `docs/journey/im-v2/IM_DEVELOPMENT_GUIDE.md`

---

## 📊 进度跟踪

| Sprint | 页面数 | 完成 | 进度 |
|--------|--------|------|------|
| P0 核心 | 5 | 1 | 20% |
| P1 主要 | 7 | 0 | 0% |
| P2 次要 | 4 | 0 | 0% |
| **总计** | **16** | **1** | **6%** |

---

## 🔧 常用工具命令

```bash
# 检查单个文件行数
wc -l lib/features/xxx/page.dart

# 检查所有页面行数
find lib -name "*_page.dart" -exec wc -l {} \; | sort -n

# 搜索硬编码颜色
grep -r "Color(0x" lib/features/

# 搜索硬编码文本
grep -r "Text('" lib/features/ | grep -v "l10n\." | grep -v "//"

# Flutter 分析
flutter analyze lib/features/xxx/
```

---

## 📎 相关文档

- [Figma 设计稿索引](../../journey/2025.11.19%20UI%20Update/figma/FIGMA_PAGE_INDEX.md)
- [设计系统规则](../../../.claude/rules/design_system_rules.md)
- [开发规范指南](../../knowledge/guides/DEVELOPMENT_GUIDE.md)
- [架构文档](../../knowledge/architecture/ARCHITECTURE.md)
