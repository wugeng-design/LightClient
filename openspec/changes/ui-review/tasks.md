# UI 走查任务清单

> **状态**: ⏸️ 阻塞中 - 等待 IM 底层稳定
> **阻塞原因**: im-quality-review P0+P1 需要先完成
> **当前进度**: 1/16 (6%)

---

## 1. P0 核心页面 (预计 2h)

| 任务 | 页面 | Figma | 状态 |
|------|------|-------|------|
| 1.1 | splash_screen.dart | 1442:10158 | ✅ |
| 1.2 | login_page.dart | 973:14714 | ⬜ |
| 1.3 | home_page.dart | 1156:8538 | ⬜ |
| 1.4 | messages_page.dart | 1167:14520 | ⬜ |
| 1.5 | profile_page.dart | 1282:10228 | ⬜ |

---

## 2. P1 主要功能 (预计 3h)

| 任务 | 页面 | Figma | 状态 |
|------|------|-------|------|
| 2.1 | course_detail_page.dart | 1295:13494 | ⬜ |
| 2.2 | lesson_detail_page.dart | 1167:13109 | ⬜ |
| 2.3 | workspace_page.dart | 1294:12150 | ⬜ |
| 2.4 | course_list_page.dart | 1167:14152 | ⬜ |
| 2.5 | homework_list_page.dart | - | ⬜ |
| 2.6 | create_homework_page.dart | 1295:13868 | ⬜ |
| 2.7 | edit_profile_page.dart | 1282:10283 | ⬜ |

---

## 3. P2 次要功能 (预计 1h)

| 任务 | 页面 | Figma | 状态 |
|------|------|-------|------|
| 3.1 | reset_password_page.dart | 973:14781 | ⬜ |
| 3.2 | change_password_page.dart | 1282:10302 | ⬜ |
| 3.3 | feedback_page.dart | 1282:10322 | ⬜ |
| 3.4 | about_page.dart | - | ⬜ |

---

## 4. P3 IM 模块 (独立计划)

> IM 模块走查依赖底层稳定，参见 `im-quality-review/reference/IM_ACCEPTANCE_CHECKLIST.md`

| 任务 | 页面 | 状态 |
|------|------|------|
| 4.1 | conversation_list_page.dart | ⏸️ 阻塞 |
| 4.2 | chat_detail_page.dart | ⏸️ 阻塞 |
| 4.3 | contact_list_page.dart | ⏸️ 阻塞 |
| 4.4 | group_detail_page.dart | ⏸️ 阻塞 |
| 4.5 | ... (共 15+ 页面) | ⏸️ 阻塞 |

---

## 依赖关系

```
im-quality-review (P0+P1)
    ↓ 完成后解除阻塞
ui-review (P0-P2)
    ↓ 完成后
ui-review (P3 IM)
```

---

## 检查清单参考

- 检查维度: `reference/UI_REVIEW_CHECKLIST.md`
- Figma 设计稿索引: `reference/FIGMA_PAGE_INDEX.md` (从 add-ui-features 迁移)

---

**创建时间**: 2025-11-26
**迁移时间**: 2025-12-01
**从**: `docs/work/2025.11.26 UI Review/`
