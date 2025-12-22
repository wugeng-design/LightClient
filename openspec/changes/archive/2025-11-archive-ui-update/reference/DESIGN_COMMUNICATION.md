# 设计/后端沟通清单

> 记录需要与设计师或后端确认的内容
>
> **创建日期**: 2025-11-19
> **状态**: 待沟通

---

## 一、需要后端支持

### 1.1 API 新增需求

| 需求 | 说明 | 优先级 | 状态 |
|------|------|--------|------|
| `/home` 问候语 | HomeHeader 需要显示问候语，建议由 API 下发 | P2 | 待确认 |
| 配置 API | 下发各种限制配置（文件大小、图片数量、字数限制等） | P2 | 待确认 |

---

## 二、需要设计确认

### 2.1 图标资源

| 位置 | 需求 | 状态 |
|------|------|------|
| Tab 导航 | 4个 Tab 的图标（选中/未选中） | 待确认是否有 SVG |

**备注**: 如果 Figma 中没有导出图标，暂时使用 Material Icons 占位

### 2.2 缺失的设计稿

| 页面/组件 | 需求 | 状态 |
|-----------|------|------|
| LessonCard 4种类型 | 需要确认所有类型的样式是否完整 | 待确认 |
| 空状态设计 | 首页无课程、工作台学生视图等空状态 | 待确认 |
| 骨架屏设计 | 加载中的骨架屏样式 | 待确认 |
| 错误状态设计 | 加载失败的错误提示样式 | 待确认 |

### 2.3 交互细节

| 问题 | 说明 | 状态 |
|------|------|------|
| HomeHeader "全部课程" | 点击后跳转到哪个页面？ | **已确认**: 显示当前列表第一个 lesson 的 Course |
| 直播课状态判断 | 如何区分"进入直播"和"直播已结束"？ | 待确认 |

---

## 三、Figma 链接汇总

| 页面 | Figma 链接 | 备注 |
|------|-----------|------|
| HomePage - 布局 | https://www.figma.com/design/11pWTp5EP0VITwCsLNwhbK/?node-id=1156-8538&m=dev | 首页整体 |
| HomePage - 卡片 | https://www.figma.com/design/11pWTp5EP0VITwCsLNwhbK/?node-id=1267-9103&m=dev | LessonCard |
| LessonCard - 全部课程 | https://www.figma.com/design/11pWTp5EP0VITwCsLNwhbK/?node-id=1167-14152&m=dev | 另一种样式 |
| WorkspacePage | https://www.figma.com/design/11pWTp5EP0VITwCsLNwhbK/?node-id=1294-12150&m=dev | 老师视图 |
| ProfilePage | https://www.figma.com/design/11pWTp5EP0VITwCsLNwhbK/?node-id=1282-10228&m=dev | 个人中心 |
| FeedbackPage | https://www.figma.com/design/11pWTp5EP0VITwCsLNwhbK/?node-id=1282-10322&m=dev | 问题反馈 |

---

## 四、配置类需求

需要创建一个配置类来管理可配置的限制值（后续可能由 API 下发）：

```dart
/// 应用配置类
class AppConfig {
  // 文件上传
  static const int maxFileSize = 50; // MB

  // 图片
  static const int maxFeedbackImages = 4;
  static const String imageCompressionQuality = 'medium'; // low/medium/high

  // 文本
  static const int maxFeedbackChars = 500;

  // 后续可能改为从 API 获取
  // static Future<void> fetchFromApi() async { ... }
}
```

---

## 五、沟通记录

| 日期 | 沟通对象 | 内容 | 结果 |
|------|---------|------|------|
| | | | |

---

**下一步**: 与设计师/后端逐项确认上述内容
