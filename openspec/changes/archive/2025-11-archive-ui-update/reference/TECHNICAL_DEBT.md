# 技术债务登记

> **创建时间**: 2025-11-19
> **更新时间**: 2025-11-19
> **状态**: 活跃

---

## 一、债务分类

| 优先级 | 说明 | 处理时间 |
|--------|------|---------|
| 🔴 P0 | 阻塞性问题，必须立即处理 | 当前Sprint |
| 🟠 P1 | 重要问题，需要尽快处理 | 下个Sprint |
| 🟡 P2 | 一般问题，计划处理 | 本季度 |
| 🟢 P3 | 低优先级，有空处理 | 未来 |

---

## 二、当前技术债务

### TD-001: 富文本编辑器

| 字段 | 值 |
|------|-----|
| ID | TD-001 |
| 优先级 | 🟠 P1 |
| 创建日期 | 2025-11-19 |
| 状态 | ⬜ 待处理 |
| 影响范围 | CreateHomeworkPage |
| 描述 | 新建作业的"作业要求"字段需要富文本编辑器，支持图片插入 |
| 临时方案 | 使用普通TextField，标记TODO |
| 永久方案 | 集成flutter_quill或类似库 |
| 负责人 | - |
| 预计工时 | 2-3天 |

**相关代码位置**:
```dart
// lib/features/workspace/presentation/pages/create_homework_page.dart
TextField(
  // TODO: TD-001 - 替换为富文本编辑器
  decoration: InputDecoration(labelText: '作业要求'),
  maxLines: 5,
)
```

---

### TD-002: 文件上传组件

| 字段 | 值 |
|------|-----|
| ID | TD-002 |
| 优先级 | 🟠 P1 |
| 创建日期 | 2025-11-19 |
| 状态 | ⬜ 待处理 |
| 影响范围 | CreateHomeworkPage, FeedbackPage |
| 描述 | 需要文件上传组件，支持pdf/ppt/png/jpeg，最大20MB |
| 临时方案 | 显示占位按钮，不实际上传 |
| 永久方案 | 实现AppFileUploader组件，调用fileRepository |
| 负责人 | - |
| 预计工时 | 2天 |

**API接口**: `POST /api/v1/files/upload`

**相关代码位置**:
```dart
// lib/shared/widgets/form/app_file_uploader.dart
// TODO: TD-002 - 实现文件上传组件
```

---

### TD-003: 图片选择器组件

| 字段 | 值 |
|------|-----|
| ID | TD-003 |
| 优先级 | 🟠 P1 |
| 创建日期 | 2025-11-19 |
| 状态 | ⬜ 待处理 |
| 影响范围 | FeedbackPage |
| 描述 | 问题反馈需要图片选择器，支持0-4张图片 |
| 临时方案 | 显示占位区域 |
| 永久方案 | 实现AppImagePicker组件，集成image_picker |
| 负责人 | - |
| 预计工时 | 1天 |

**相关代码位置**:
```dart
// lib/shared/widgets/form/app_image_picker.dart
// TODO: TD-003 - 实现图片选择器组件
```

---

### TD-004: 视频播放器

| 字段 | 值 |
|------|-----|
| ID | TD-004 |
| 优先级 | 🟡 P2 |
| 创建日期 | 2025-11-19 |
| 状态 | ⬜ 待处理 |
| 影响范围 | LessonDetailPage (录播课) |
| 描述 | 录播课需要全屏视频播放器 |
| 临时方案 | 显示视频文件信息，不实际播放 |
| 永久方案 | 集成video_player或better_player |
| 负责人 | - |
| 预计工时 | 2-3天 |

**相关代码位置**:
```dart
// lib/shared/widgets/common/video_player.dart
// TODO: TD-004 - 实现视频播放器组件
```

---

### TD-005: 作业预览页面

| 字段 | 值 |
|------|-----|
| ID | TD-005 |
| 优先级 | 🟡 P2 |
| 创建日期 | 2025-11-19 |
| 状态 | ⬜ 待处理 |
| 影响范围 | CreateHomeworkPage |
| 描述 | 新建作业需要预览功能，支持确认发布和返回修改 |
| 临时方案 | 直接保存，跳过预览 |
| 永久方案 | 实现HomeworkPreviewPage |
| 负责人 | - |
| 预计工时 | 1天 |

---

### TD-006: 草稿保存功能

| 字段 | 值 |
|------|-----|
| ID | TD-006 |
| 优先级 | 🟡 P2 |
| 创建日期 | 2025-11-19 |
| 状态 | ⬜ 待处理 |
| 影响范围 | CreateHomeworkPage |
| 描述 | 新建作业需要支持草稿保存，防止意外丢失 |
| 临时方案 | 不保存草稿 |
| 永久方案 | 使用SharedPreferences或Drift本地存储 |
| 负责人 | - |
| 预计工时 | 1天 |

---

### TD-007: 班级总览页面 (二期)

| 字段 | 值 |
|------|-----|
| ID | TD-007 |
| 优先级 | 🟢 P3 |
| 创建日期 | 2025-11-19 |
| 状态 | ⏸️ 暂缓 |
| 影响范围 | WorkspacePage |
| 描述 | 老师工作台需要班级总览统计功能 |
| 临时方案 | 入口禁用 |
| 永久方案 | 二期开发 |
| 负责人 | - |
| 预计工时 | 3-5天 |

---

### TD-008: 学员详情页面 (二期)

| 字段 | 值 |
|------|-----|
| ID | TD-008 |
| 优先级 | 🟢 P3 |
| 创建日期 | 2025-11-19 |
| 状态 | ⏸️ 暂缓 |
| 影响范围 | WorkspacePage |
| 描述 | 老师工作台需要查看学员详情功能 |
| 临时方案 | 入口禁用 |
| 永久方案 | 二期开发 |
| 负责人 | - |
| 预计工时 | 2-3天 |

---

### TD-009: 直播功能集成

| 字段 | 值 |
|------|-----|
| ID | TD-009 |
| 优先级 | 🟡 P2 |
| 创建日期 | 2025-11-19 |
| 状态 | ⬜ 待处理 |
| 影响范围 | LessonDetailPage (直播课) |
| 描述 | 直播课需要集成直播SDK (liveLink/liveProvider) |
| 临时方案 | "进入直播"按钮禁用或打开外部链接 |
| 永久方案 | 集成声网/腾讯云等直播SDK |
| 负责人 | - |
| 预计工时 | 5-7天 |

---

### TD-010: i18n国际化

| 字段 | 值 |
|------|-----|
| ID | TD-010 |
| 优先级 | 🟡 P2 |
| 创建日期 | 2025-11-19 |
| 状态 | ⬜ 待处理 |
| 影响范围 | 全局 |
| 描述 | 需要支持中英文国际化 |
| 临时方案 | 硬编码中文 |
| 永久方案 | 使用intl包实现i18n |
| 负责人 | - |
| 预计工时 | 3-5天 |

---

### TD-011: 离线缓存

| 字段 | 值 |
|------|-----|
| ID | TD-011 |
| 优先级 | 🟢 P3 |
| 创建日期 | 2025-11-19 |
| 状态 | ⬜ 待处理 |
| 影响范围 | 全局 |
| 描述 | 课程数据需要离线缓存支持 |
| 临时方案 | 每次重新请求 |
| 永久方案 | 使用Drift本地数据库缓存 |
| 负责人 | - |
| 预计工时 | 3-5天 |

---

### TD-012: PC端侧边栏导航

| 字段 | 值 |
|------|-----|
| ID | TD-012 |
| 优先级 | 🟢 P3 |
| 创建日期 | 2025-11-19 |
| 状态 | ⬜ 待处理 |
| 影响范围 | DesktopLayout |
| 描述 | PC端需要侧边栏导航而不是底部Tab |
| 临时方案 | 沿用底部Tab |
| 永久方案 | 实现NavigationRail侧边栏 |
| 负责人 | - |
| 预计工时 | 2天 |

---

### TD-013: LessonType枚举统一

| 字段 | 值 |
|------|-----|
| ID | TD-013 |
| 优先级 | 🟠 P1 |
| 创建日期 | 2025-11-19 |
| 状态 | ⬜ 待处理 |
| 影响范围 | LessonCard, LessonTypeTag |
| 描述 | Widget层有独立的LessonType枚举，需统一为domain层的枚举 |
| 临时方案 | 保持两个枚举，手动映射 |
| 永久方案 | 删除widget层枚举，统一使用`shared/domain/enums/lesson_type.dart` |
| 负责人 | - |
| 预计工时 | 0.5天 |

**相关文件**:
- `shared/widgets/lesson/lesson_card.dart` - 删除本地枚举
- `shared/widgets/lesson/lesson_type_tag.dart` - 更新导入

**映射关系**:
- live → LessonType.live
- recorded → LessonType.video
- article → LessonType.text
- discussion → LessonType.discussion

---

### TD-014: TabNavigation溢出问题

| 字段 | 值 |
|------|-----|
| ID | TD-014 |
| 优先级 | 🟠 P1 |
| 创建日期 | 2025-11-19 |
| 状态 | ⬜ 待处理 |
| 影响范围 | TabNavigation, MobileLayout |
| 描述 | 底部Tab在布局拉伸或压缩时元素溢出 |
| 临时方案 | - |
| 永久方案 | 修复布局约束和动态尺寸 |
| 负责人 | - |
| 预计工时 | 0.5天 |

**问题清单**:
```dart
// lib/app/navigation/tab_navigation.dart

1. Column没有限制尺寸
   - 缺少 mainAxisSize: MainAxisSize.min

2. 固定padding导致溢出
   - EdgeInsets.symmetric(vertical: 8) 在小屏幕溢出
   - SizedBox(height: 4) 固定间距

3. 文本无溢出处理
   - 缺少 maxLines: 1
   - 缺少 overflow: TextOverflow.ellipsis

4. 图标容器与动态尺寸不匹配
   - SizedBox(width: 24, height: 24) 固定
   - iconSize 是动态计算的

5. Tab项宽度不均匀
   - 应使用 Expanded 包裹

6. 缺少SafeArea
   - 没有处理底部安全区域
```

**修复方案**:
```dart
// 动态计算内部间距
final verticalPadding = (tabHeight * 0.1).clamp(4.0, 8.0);
final iconTextSpacing = (tabHeight * 0.05).clamp(2.0, 4.0);

// 使用 Expanded 和 SafeArea
SafeArea(
  top: false,
  child: Row(
    children: List.generate(..., (index) {
      return Expanded(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(size: iconSize),
            SizedBox(height: iconTextSpacing),
            Text(maxLines: 1, overflow: TextOverflow.ellipsis),
          ],
        ),
      );
    }),
  ),
)
```

---

### TD-015: SidebarNavigation硬编码和溢出

| 字段 | 值 |
|------|-----|
| ID | TD-015 |
| 优先级 | 🟡 P2 |
| 创建日期 | 2025-11-19 |
| 状态 | ⬜ 待处理 |
| 影响范围 | SidebarNavigation, DesktopLayout |
| 描述 | 侧边栏有硬编码文本和收起状态溢出风险 |
| 临时方案 | - |
| 永久方案 | 国际化文本，修复收起状态布局 |
| 负责人 | - |
| 预计工时 | 0.5天 |

**问题清单**:
```dart
// lib/app/navigation/sidebar_navigation.dart

1. 硬编码文本需要i18n
   - 'AriseEdx' → l10n.appName
   - '教育平台' → l10n.appDescription
   - '用户' → 应显示真实用户名
   - 'v1.0.0' → 应读取真实版本号

2. 收起状态(isNarrow)溢出风险
   - _buildSidebarHeader: Row中IconButton可能溢出
   - 应使用 Flexible 或限制尺寸

3. 没有显示真实用户信息
   - 底部用户区域应读取 AuthProvider
   - 显示用户头像、名称、角色
```

---

### TD-017: 文档清理

| 字段 | 值 |
|------|-----|
| ID | TD-017 |
| 优先级 | 🟡 P2 |
| 创建日期 | 2025-11-19 |
| 状态 | ⬜ 待处理 |
| 影响范围 | docs/ |
| 描述 | 多个文档需要清理或更新以保持与代码同步 |
| 临时方案 | - |
| 永久方案 | 删除过时文档，更新引用 |
| 负责人 | - |
| 预计工时 | 0.5天 |

**清理清单**:
```
删除:
□ docs/guides/PERMISSIONS_GUIDE.md - 对应代码将删除

更新:
□ docs/DIRECTORY_GUIDE.md - 添加规划文档引用
□ docs/README.md - 移除 api/endpoints/ 引用（目录不存在）

归档:
□ 确认 archived/ 中的旧文档是否需要清理
```

---

### TD-016: NavigationConstants需要重构

| 字段 | 值 |
|------|-----|
| ID | TD-016 |
| 优先级 | 🟠 P1 |
| 创建日期 | 2025-11-19 |
| 状态 | ⬜ 待处理 |
| 影响范围 | 全局导航系统 |
| 描述 | 导航常量需要从5-Tab改为4-Tab，添加角色判断和Badge |
| 临时方案 | - |
| 永久方案 | Phase 1 统一重构 |
| 负责人 | - |
| 预计工时 | 包含在Phase 1 |

**重构内容**:
```dart
// lib/app/navigation/navigation_constants.dart

1. Tab结构: 5 → 4
   - 删除 Schedule
   - 合并 Workspace/学习

2. 添加角色判断
   - getPages(bool isTeacher)
   - getTabItems(context, isTeacher)

3. TabItemData添加Badge支持
   - badge: bool 或 badgeCount: int

4. 引用旧页面
   - HomePage → HomePage
   - ProfilePage → ProfilePage
```

---

### TD-021: 缺失的 Repository 实现

| 字段 | 值 |
|------|-----|
| ID | TD-021 |
| 优先级 | 🟠 P1 |
| 创建日期 | 2025-11-19 |
| 状态 | ⬜ 待处理 |
| 影响范围 | Phase 4 (ProfilePage, FeedbackPage) |
| 描述 | 需要创建两个新的 Repository 来支持个人信息编辑和问题反馈 |
| 临时方案 | - |
| 永久方案 | 创建对应的 Repository、DataSource、Model |
| 负责人 | - |
| 预计工时 | 1-2天 |

**需要创建**:
```dart
// 1. UserRepository
// lib/shared/domain/repositories/user_repository.dart
abstract class UserRepository {
  Future<void> updateProfile({
    String? nickname,
    String? avatar,
    // ...其他字段
  });
}

// 2. FeedbackRepository
// lib/shared/domain/repositories/feedback_repository.dart
abstract class FeedbackRepository {
  Future<void> submitFeedback({
    required String type,
    required String description,
    List<String>? imageUrls,
  });
}
```

**依赖**:
- 需要与后端确认 API 接口设计
- 已记录到 DESIGN_COMMUNICATION.md

---

## 三、已解决的技术债务

| ID | 描述 | 解决日期 | 解决方案 |
|----|------|---------|---------|
| - | - | - | - |

---

## 四、技术债务统计

### 4.1 按优先级统计

| 优先级 | 数量 | 占比 |
|--------|------|------|
| 🔴 P0 | 0 | 0% |
| 🟠 P1 | 8 | 44% |
| 🟡 P2 | 7 | 39% |
| 🟢 P3 | 3 | 17% |
| **总计** | **18** | **100%** |

### 4.2 按状态统计

| 状态 | 数量 |
|------|------|
| ⬜ 待处理 | 16 |
| 🔄 进行中 | 0 |
| ✅ 已完成 | 0 |
| ⏸️ 暂缓 | 2 |

### 4.3 预计总工时

- P1债务: ~8-9天 (TD-001~003, TD-013~014, TD-016, TD-021)
- P2债务: ~13天 (TD-004~006, TD-009~010, TD-015, TD-017)
- P3债务: ~10天 (TD-007~008, TD-011~012)
- **总计**: ~31-32天

### 4.4 导航系统相关债务

| ID | 描述 | 优先级 | 处理时机 |
|----|------|--------|---------|
| TD-014 | TabNavigation溢出 | P1 | Phase 1 |
| TD-015 | SidebarNavigation硬编码 | P2 | Phase 1 |
| TD-016 | NavigationConstants重构 | P1 | Phase 1 |

---

## 五、添加新债务指南

### 5.1 何时记录

- 使用临时方案绕过问题时
- 发现需要重构但当前无法处理时
- 使用TODO/FIXME注释时
- 跳过测试或文档时

### 5.2 记录模板

```markdown
### TD-XXX: [债务名称]

| 字段 | 值 |
|------|-----|
| ID | TD-XXX |
| 优先级 | [🔴/🟠/🟡/🟢] [P0/P1/P2/P3] |
| 创建日期 | YYYY-MM-DD |
| 状态 | ⬜ 待处理 |
| 影响范围 | [受影响的模块/页面] |
| 描述 | [详细描述问题] |
| 临时方案 | [当前使用的临时解决方案] |
| 永久方案 | [理想的永久解决方案] |
| 负责人 | - |
| 预计工时 | X天 |
```

### 5.3 代码中的标记

```dart
// TODO: TD-XXX - [简短描述]
// 参考 docs/TECHNICAL_DEBT.md
```

---

## 六、更新日志

| 日期 | 更新内容 |
|------|---------|
| 2025-11-19 | 初始版本，记录12项技术债务 (TD-001~012) |
| 2025-11-19 | 添加导航系统债务 TD-013~016 (LessonType统一、TabNavigation溢出、SidebarNavigation硬编码、NavigationConstants重构) |
| 2025-11-19 | 添加文档清理债务 TD-017 (PERMISSIONS_GUIDE删除、DIRECTORY_GUIDE更新) |
