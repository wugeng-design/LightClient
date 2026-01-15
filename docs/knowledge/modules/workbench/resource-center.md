# 资料中心模块

> 更新: 2025-01-14
> 状态: ✅ 基础功能已实现
> 模块路径: `lib/features/workspace/`
> OpenSpec: `openspec/archive/2025-01-workbench/`

---

## 概述

资料中心模块允许用户查看和预览课程资料，支持文件夹导航、图片预览、PDF 查看和文件下载。

## 功能清单

| 功能 | 状态 | 说明 |
|------|------|------|
| 资料列表展示 | ✅ | 分页加载文档列表 |
| 文件夹导航 | ✅ | 支持多级目录结构 |
| 图片预览 | ✅ | 支持缩放查看 (PhotoView) |
| PDF 预览 | ✅ | 应用内查看 (pdfrx) |
| 视频播放 | ✅ | 应用内播放 (复用录播课播放器) |
| 文件下载 | ✅ | 下载到临时目录并打开 |
| 下载进度 | ✅ | 显示下载中对话框 |
| 空状态 | ✅ | 暂无资料提示 |
| 错误处理 | ✅ | 加载失败可重试 |

## 支持的文件类型

### 图片预览 (应用内)
| 扩展名 | 说明 |
|--------|------|
| jpg/jpeg | JPEG 图片 |
| png | PNG 图片 |
| gif | GIF 动图 |
| webp | WebP 图片 |
| bmp | BMP 位图 |

### PDF 预览 (应用内)
| 扩展名 | 说明 |
|--------|------|
| pdf | PDF 文档 |

### 视频播放 (应用内)
| 扩展名 | 说明 |
|--------|------|
| mp4 | MP4 视频 |
| mov | MOV 视频 |
| avi | AVI 视频 |
| mkv | MKV 视频 |
| webm | WebM 视频 |
| m4v | M4V 视频 |
| flv | FLV 视频 |

### 其他文件 (系统应用打开)
| 扩展名 | 说明 |
|--------|------|
| doc/docx | Word 文档 |
| xls/xlsx | Excel 表格 |
| ppt/pptx | PowerPoint |
| 其他 | 调用系统默认应用 |

## 关键文件

### 表现层
| 文件 | 说明 |
|------|------|
| `presentation/pages/resource_center_page.dart` | 资料中心主页（含查看器） |
| `presentation/widgets/file_type_icon.dart` | 文件类型图标组件 |

### 领域层
| 文件 | 说明 |
|------|------|
| `domain/entities/document.dart` | 文档实体定义 |
| `domain/repositories/document_repository.dart` | 仓库接口 |

### 数据层
| 文件 | 说明 |
|------|------|
| `data/repositories/document_repository_impl.dart` | 仓库实现 |

## Document 实体

```dart
class Document {
  final int id;
  final String name;
  final bool isFolder;
  final bool isFile;
  final DocumentFile? file;
}

class DocumentFile {
  final String filename;
  final int size;
  final String formattedSize;
}
```

## 页面状态机

```dart
enum _DocumentListStatus {
  initial,   // 初始状态
  loading,   // 加载中
  loaded,    // 加载完成
  error,     // 加载失败
}
```

## 状态流转

```
initial → loading → loaded
                  ↘ error → (retry) → loading
```

## API 依赖

| API | 方法 | 说明 |
|-----|------|------|
| `/api/v1/documents` | GET | 获取文档列表 |
| `/api/v1/documents/:id/download` | GET | 获取下载链接 |

### 请求参数
```dart
repository.getDocuments(
  parentId: int?,    // 父文件夹ID，null为根目录
  page: int,         // 页码
  pageSize: int,     // 每页数量 (默认50)
);
```

## 第三方依赖

| 包名 | 版本 | 用途 |
|------|------|------|
| `photo_view` | - | 图片缩放预览 |
| `pdfrx` | - | PDF 渲染 |
| `open_file` | - | 调用系统应用打开文件 |
| `path_provider` | - | 获取临时目录 |
| `dio` | - | 文件下载 |

## 实现细节

### 视频播放逻辑
- 视频文件（mp4/mov/avi/mkv/webm/m4v/flv）不走下载逻辑
- 直接使用 `VideoPlayerWidget` 进行应用内播放
- 复用录播课的视频播放器组件，保持播放体验一致
- 支持自动播放、全屏、进度条等完整功能

### 文件处理流程
```
用户点击文件
    ↓
判断文件类型
    ↓
├─ 视频文件 → 直接播放（VideoPlayerWidget）
├─ 图片文件 → 下载后预览（PhotoView）
├─ PDF 文件 → 下载后查看（pdfrx）
└─ 其他文件 → 下载后用系统应用打开
```

## 待完成功能 (Backlog)

以下功能在 openspec 中规划，待后端 API 就绪后实现：

| 功能 | 优先级 | 依赖 |
|------|--------|------|
| 资料分类筛选 | P0 | 后端 API |
| 资料搜索 | P0 | 后端 API |
| 图片加载优化（缓存） | P1 | - |
| 视频转码状态展示 | P1 | 后端 API |

## 后端依赖状态

| 依赖项 | 状态 | 说明 |
|--------|------|------|
| 资料 CRUD API | ✅ 已实现 | 基础增删改查 |
| 权限控制 | ✅ 已实现 | 按用户权限过滤 |
| 图片签名 URL | ✅ 已实现 | 私有读取支持 |
| Cloudflare 视频 | ⏳ 待开发 | 视频点播适配 |

---

## 使用示例

### 进入资料中心
```dart
// 从工作台进入根目录
Navigator.pushNamed(context, RouteNames.resourceCenter);

// 进入子文件夹
Navigator.of(context).push(
  MaterialPageRoute(
    builder: (_) => ResourceCenterPage(
      parentId: folderId,
      title: folderName,
    ),
  ),
);
```

---

## 相关文档

- [工作台模块概览](./README.md)
- [课程列表模块](./course-list.md)
- [教学反馈模块](./teaching-feedback.md)
