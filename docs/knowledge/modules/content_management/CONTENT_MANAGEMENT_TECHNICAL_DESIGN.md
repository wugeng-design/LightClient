# 内容管理技术方案文档

> **文档版本**: v1.0
> **创建日期**: 2025-11-24
> **维护者**: AriseEdx 开发团队
> **适用范围**: 富文本编辑、多媒体处理、文件上传

---

## 目录

- [1. 需求概述](#1-需求概述)
- [2. 架构设计](#2-架构设计)
- [3. 技术选型](#3-技术选型)
- [4. 实现细节](#4-实现细节)
- [5. API 设计](#5-api-设计)
- [6. 数据模型](#6-数据模型)
- [7. 前端组件](#7-前端组件)
- [8. 安全考虑](#8-安全考虑)
- [9. 性能优化](#9-性能优化)
- [10. 测试方案](#10-测试方案)
- [11. 部署方案](#11-部署方案)
- [12. 监控维护](#12-监控维护)
- [13. FAQ](#13-faq)

---

## 1. 需求概述

### 1.1 业务场景

| 场景 | 需求 | 涉及功能 |
|------|------|----------|
| 课程学习 | 查看富文本内容、视频、PDF、音频 | 内容展示 |
| 作业提交 | 编辑富文本、上传附件 | 内容编辑 + 文件上传 |
| 问题反馈 | 多图上传、日志上传 | 多文件上传 |
| 讨论课 | 查看附件、下载文件 | 文件预览/下载 |

### 1.2 功能清单

**Phase 1 & 2: 内容展示 (已完成)**
- [x] HTML 富文本渲染
- [x] 图片预览（缩放、拖拽）
- [x] PDF 内置查看
- [x] 视频内置播放
- [x] 音频内置播放
- [x] 附件下载

**Phase 3: 内容编辑 (待实现)**
- [ ] 富文本编辑器（所见即所得）
- [ ] 图片上传（先上传后插入）
- [ ] 附件上传（多文件）

**Phase 4: 问题反馈 (待实现)**
- [ ] 多图上传（批量选择）
- [ ] 日志压缩包上传

---

## 2. 架构设计

### 2.1 整体架构

```
┌─────────────────────────────────────────────────────────────┐
│                       前端 (Flutter)                          │
├─────────────────────────────────────────────────────────────┤
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐      │
│  │ 富文本编辑器  │  │ 文件上传组件  │  │ 媒体预览组件  │      │
│  └──────────────┘  └──────────────┘  └──────────────┘      │
│           │                │                   │             │
│           ↓                ↓                   ↓             │
│  ┌──────────────────────────────────────────────────┐       │
│  │          内容管理 Service Layer                   │       │
│  └──────────────────────────────────────────────────┘       │
└─────────────────────────────────────────────────────────────┘
                              ↕ HTTP/WebSocket
┌─────────────────────────────────────────────────────────────┐
│                       后端 (API Server)                       │
├─────────────────────────────────────────────────────────────┤
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐      │
│  │ 文件上传接口  │  │ 内容管理接口  │  │ CDN 分发      │      │
│  └──────────────┘  └──────────────┘  └──────────────┘      │
│           │                │                   │             │
│           ↓                ↓                   ↓             │
│  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐         │
│  │ 对象存储(OSS)│  │  数据库     │  │  文件清理    │         │
│  └─────────────┘  └─────────────┘  └─────────────┘         │
└─────────────────────────────────────────────────────────────┘
```

### 2.2 数据流

**内容创建流程**:
```
1. 用户编辑内容
   ↓
2. 上传图片/附件（实时）
   → 存储到临时目录 (/temp/)
   → 返回临时 URL
   ↓
3. 插入到 HTML 中
   ↓
4. 用户提交表单
   ↓
5. 后端处理
   → 解析 HTML，找到临时文件
   → 移动到正式目录 (/permanent/)
   → 更新 URL
   ↓
6. 保存到数据库
```

**内容查看流程**:
```
1. 请求课程/作业详情
   ↓
2. 返回 HTML 内容 + 附件列表
   ↓
3. 渲染 HTML
   → 图片: 自动加载
   → PDF/视频/音频: 点击预览（内置组件）
   → 其他文件: 下载后打开
```

---

## 3. 技术选型

### 3.1 前端技术栈

| 功能 | 技术选型 | 版本 | 理由 |
|------|----------|------|------|
| HTML 渲染 | flutter_html | 3.0.0-beta.2 | 主题适配好，可扩展 |
| 富文本编辑 | html_editor_enhanced | ^2.6.0 | 所见即所得，支持图片上传 |
| PDF 查看 | pdfrx | 2.2.16 | 免费开源，跨平台 |
| 视频播放 | chewie + video_player | 1.8.5 + 2.9.2 | 官方推荐 |
| 音频播放 | just_audio | 0.9.40 | 功能强大，社区活跃 |
| 图片处理 | photo_view + cached_network_image | 0.15.0 + 3.4.1 | 缩放流畅，缓存完善 |
| 文件上传 | dio + file_picker | 5.7.0 + 10.3.3 | 进度跟踪，类型过滤 |

### 3.2 后端技术要求

| 功能 | 技术要求 |
|------|----------|
| 文件存储 | 对象存储服务（OSS/S3/MinIO） |
| 图片处理 | 压缩、裁剪、格式转换 |
| 文件清理 | 定时任务（清理过期临时文件） |
| CDN | 静态资源加速 |
| 防盗链 | Token 或 Referer 验证 |

### 3.3 文件类型支持

| 分类 | 扩展名 | 预览方式 | 最大大小 |
|------|--------|----------|----------|
| 图片 | jpg, jpeg, png, gif, webp, bmp | 内置预览 | 5 MB |
| 文档 | pdf | 内置预览 | 50 MB |
| 视频 | mp4, avi, mov, mkv, webm | 内置播放 | 100 MB |
| 音频 | mp3, m4a, wav, aac, ogg | 内置播放 | 20 MB |
| 办公 | doc, docx, xls, xlsx, ppt, pptx | 下载后打开 | 50 MB |
| 压缩 | zip, rar | 下载 | 100 MB |

---

## 4. 实现细节

### 4.1 图片上传流程

#### 4.1.1 前端实现

**文件**: `lib/shared/services/upload_service.dart`

```dart
class UploadService {
  final Dio _dio;

  UploadService(this._dio);

  /// 上传图片到临时目录
  /// 返回临时 URL (24小时有效)
  Future<UploadResult> uploadImageTemp(File imageFile) async {
    // 1. 验证文件
    final fileSize = await imageFile.length();
    if (fileSize > 5 * 1024 * 1024) {
      throw Exception('图片大小不能超过 5MB');
    }

    // 2. 压缩图片（如果需要）
    File fileToUpload = imageFile;
    if (fileSize > 1 * 1024 * 1024) {
      fileToUpload = await _compressImage(imageFile);
    }

    // 3. 上传到服务器
    final formData = FormData.fromMap({
      'file': await MultipartFile.fromFile(
        fileToUpload.path,
        filename: basename(fileToUpload.path),
      ),
      'type': 'image',
      'category': 'temp', // 临时文件标记
    });

    final response = await _dio.post(
      '/api/upload/temp',
      data: formData,
      onSendProgress: (sent, total) {
        // 进度回调
        print('上传进度: ${(sent / total * 100).toStringAsFixed(0)}%');
      },
    );

    return UploadResult.fromJson(response.data);
  }

  /// 压缩图片
  Future<File> _compressImage(File imageFile) async {
    final result = await FlutterImageCompress.compressAndGetFile(
      imageFile.absolute.path,
      '${imageFile.path}_compressed.jpg',
      quality: 85,
      minWidth: 1920,
      minHeight: 1080,
    );
    return result ?? imageFile;
  }

  /// 上传附件（通用）
  Future<UploadResult> uploadAttachment(
    File file, {
    Function(int sent, int total)? onProgress,
  }) async {
    final formData = FormData.fromMap({
      'file': await MultipartFile.fromFile(
        file.path,
        filename: basename(file.path),
      ),
      'type': 'attachment',
      'category': 'temp',
    });

    final response = await _dio.post(
      '/api/upload/temp',
      data: formData,
      onSendProgress: onProgress,
    );

    return UploadResult.fromJson(response.data);
  }
}

/// 上传结果
class UploadResult {
  final String url;         // 临时 URL
  final String fileId;      // 文件 ID（用于后端关联）
  final int size;           // 文件大小
  final DateTime expiresAt; // 过期时间

  UploadResult({
    required this.url,
    required this.fileId,
    required this.size,
    required this.expiresAt,
  });

  factory UploadResult.fromJson(Map<String, dynamic> json) {
    return UploadResult(
      url: json['url'],
      fileId: json['file_id'],
      size: json['size'],
      expiresAt: DateTime.parse(json['expires_at']),
    );
  }
}
```

#### 4.1.2 后端接口设计

**接口**: `POST /api/upload/temp`

**请求**:
```http
POST /api/upload/temp
Content-Type: multipart/form-data
Authorization: Bearer <token>

file: <binary>
type: image|attachment
category: temp
```

**响应**:
```json
{
  "success": true,
  "data": {
    "url": "https://cdn.example.com/temp/2025/11/24/abc123.jpg",
    "file_id": "f_abc123xyz",
    "size": 1024567,
    "expires_at": "2025-11-25T12:00:00Z"
  }
}
```

**后端逻辑**（伪代码）:
```python
@router.post("/api/upload/temp")
async def upload_temp_file(
    file: UploadFile,
    type: str,
    category: str,
    current_user: User = Depends(get_current_user)
):
    # 1. 验证文件类型和大小
    validate_file(file, type)

    # 2. 生成唯一文件名
    file_id = generate_file_id()
    ext = get_file_extension(file.filename)
    filename = f"{file_id}{ext}"

    # 3. 构建路径：temp/YYYY/MM/DD/filename
    date_path = datetime.now().strftime("%Y/%m/%d")
    relative_path = f"temp/{date_path}/{filename}"

    # 4. 上传到对象存储
    oss_client.upload(file.file, relative_path)

    # 5. 记录到数据库（用于后续清理）
    temp_file = TempFile(
        file_id=file_id,
        user_id=current_user.id,
        path=relative_path,
        size=file.size,
        expires_at=datetime.now() + timedelta(hours=24)
    )
    db.add(temp_file)
    db.commit()

    # 6. 返回 URL
    cdn_url = f"{CDN_BASE_URL}/{relative_path}"
    return {
        "url": cdn_url,
        "file_id": file_id,
        "size": file.size,
        "expires_at": temp_file.expires_at.isoformat()
    }
```

### 4.2 富文本编辑器集成

#### 4.2.1 组件实现

**文件**: `lib/shared/widgets/editor/rich_text_editor_widget.dart`

```dart
import 'package:html_editor_enhanced/html_editor.dart';

class RichTextEditorWidget extends StatefulWidget {
  const RichTextEditorWidget({
    super.key,
    this.initialContent,
    this.onChanged,
    this.height = 300,
  });

  final String? initialContent;
  final void Function(String html)? onChanged;
  final double height;

  @override
  State<RichTextEditorWidget> createState() => _RichTextEditorWidgetState();
}

class _RichTextEditorWidgetState extends State<RichTextEditorWidget> {
  final HtmlEditorController _controller = HtmlEditorController();
  final UploadService _uploadService = UploadService(Dio());

  @override
  Widget build(BuildContext context) {
    return HtmlEditor(
      controller: _controller,
      htmlEditorOptions: HtmlEditorOptions(
        hint: '请输入内容...',
        initialText: widget.initialContent,
        shouldEnsureVisible: true,
        adjustHeightForKeyboard: true,
      ),
      htmlToolbarOptions: HtmlToolbarOptions(
        defaultToolbarButtons: [
          const StyleButtons(),
          const FontSettingButtons(fontSizeUnit: false),
          const FontButtons(clearAll: false),
          const ColorButtons(),
          const ListButtons(listStyles: true),
          const ParagraphButtons(
            textDirection: false,
            lineHeight: false,
            caseConverter: false,
          ),
          const InsertButtons(
            video: false,
            audio: false,
            table: true,
            hr: true,
            otherFile: false,
          ),
        ],
        toolbarPosition: ToolbarPosition.aboveEditor,
        toolbarType: ToolbarType.nativeScrollable,
      ),
      otherOptions: OtherOptions(
        height: widget.height,
      ),
      callbacks: Callbacks(
        // 图片上传回调
        onImageUpload: (FileUpload file) async {
          try {
            // 转换为 File 对象
            final tempFile = File(file.name);
            await tempFile.writeAsBytes(file.data);

            // 上传到服务器
            final result = await _uploadService.uploadImageTemp(tempFile);

            // 清理临时文件
            await tempFile.delete();

            // 返回 URL，编辑器自动插入
            return result.url;
          } catch (e) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('图片上传失败: $e')),
            );
            return '';
          }
        },
        // 内容变化回调
        onChange: (String? html) {
          if (html != null && widget.onChanged != null) {
            widget.onChanged!(html);
          }
        },
      ),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}
```

#### 4.2.2 使用示例

```dart
class CreateAssignmentPage extends StatefulWidget {
  @override
  State<CreateAssignmentPage> createState() => _CreateAssignmentPageState();
}

class _CreateAssignmentPageState extends State<CreateAssignmentPage> {
  String _htmlContent = '';
  List<File> _attachments = [];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('新建作业')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            // 富文本编辑器
            RichTextEditorWidget(
              height: 400,
              onChanged: (html) {
                _htmlContent = html;
              },
            ),

            const SizedBox(height: 24),

            // 附件上传
            AttachmentUploadWidget(
              onFilesSelected: (files) {
                setState(() {
                  _attachments = files;
                });
              },
            ),

            const SizedBox(height: 24),

            // 提交按钮
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _submitAssignment,
                child: const Text('提交作业'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submitAssignment() async {
    // 上传附件
    final attachmentIds = <String>[];
    for (final file in _attachments) {
      final result = await UploadService(Dio()).uploadAttachment(file);
      attachmentIds.add(result.fileId);
    }

    // 提交到服务器
    await Dio().post('/api/assignments', data: {
      'content': _htmlContent,
      'attachment_ids': attachmentIds,
    });

    // 返回上一页
    Navigator.of(context).pop();
  }
}
```

### 4.3 作业提交后端处理

**接口**: `POST /api/assignments`

```python
@router.post("/api/assignments")
async def create_assignment(
    request: AssignmentCreateRequest,
    current_user: User = Depends(get_current_user)
):
    # 1. 解析 HTML 内容，找到所有临时图片
    soup = BeautifulSoup(request.content, 'html.parser')
    temp_images = []

    for img in soup.find_all('img'):
        src = img.get('src', '')
        if '/temp/' in src:
            temp_images.append(src)

    # 2. 移动临时图片到正式目录
    for temp_url in temp_images:
        # 提取文件路径
        temp_path = extract_path_from_url(temp_url)  # temp/2025/11/24/abc.jpg

        # 构建正式路径
        permanent_path = temp_path.replace('temp/', 'assignments/')

        # 移动文件（OSS 内部操作）
        oss_client.copy(temp_path, permanent_path)
        oss_client.delete(temp_path)

        # 更新 HTML 中的 URL
        new_url = f"{CDN_BASE_URL}/{permanent_path}"
        request.content = request.content.replace(temp_url, new_url)

        # 删除临时文件记录
        db.query(TempFile).filter(
            TempFile.path == temp_path
        ).delete()

    # 3. 处理附件（同样从 temp 移到 permanent）
    attachment_records = []
    for file_id in request.attachment_ids:
        temp_file = db.query(TempFile).filter(
            TempFile.file_id == file_id
        ).first()

        if temp_file:
            # 移动文件
            permanent_path = temp_file.path.replace('temp/', 'assignments/')
            oss_client.copy(temp_file.path, permanent_path)
            oss_client.delete(temp_file.path)

            # 创建正式附件记录
            attachment = Attachment(
                filename=temp_file.filename,
                path=permanent_path,
                size=temp_file.size,
                user_id=current_user.id
            )
            db.add(attachment)
            attachment_records.append(attachment)

            # 删除临时记录
            db.delete(temp_file)

    # 4. 创建作业记录
    assignment = Assignment(
        content=request.content,
        attachments=attachment_records,
        user_id=current_user.id,
        course_id=request.course_id,
        created_at=datetime.now()
    )
    db.add(assignment)
    db.commit()
    db.refresh(assignment)

    return {
        "success": True,
        "data": {
            "id": assignment.id,
            "created_at": assignment.created_at.isoformat()
        }
    }
```

### 4.4 定时清理任务

```python
from apscheduler.schedulers.asyncio import AsyncIOScheduler

scheduler = AsyncIOScheduler()

@scheduler.scheduled_job('cron', hour='*')  # 每小时执行
async def cleanup_expired_temp_files():
    """清理过期的临时文件"""

    now = datetime.now()

    # 1. 查询过期文件
    expired_files = db.query(TempFile).filter(
        TempFile.expires_at < now
    ).all()

    logger.info(f"发现 {len(expired_files)} 个过期临时文件")

    # 2. 删除文件和记录
    for temp_file in expired_files:
        try:
            # 删除 OSS 文件
            oss_client.delete(temp_file.path)

            # 删除数据库记录
            db.delete(temp_file)

            logger.info(f"已删除过期文件: {temp_file.path}")
        except Exception as e:
            logger.error(f"删除文件失败: {temp_file.path}, 错误: {e}")

    db.commit()
    logger.info("临时文件清理完成")

# 启动调度器
scheduler.start()
```

---

## 5. API 设计

### 5.1 文件上传相关

#### 5.1.1 上传文件到临时目录

```
POST /api/upload/temp
```

**请求头**:
```
Authorization: Bearer <access_token>
Content-Type: multipart/form-data
```

**请求体**:
```
file: <binary>
type: image|video|audio|document|attachment
category: temp
```

**响应**:
```json
{
  "success": true,
  "data": {
    "url": "https://cdn.example.com/temp/2025/11/24/abc123.jpg",
    "file_id": "f_abc123xyz",
    "filename": "example.jpg",
    "size": 1024567,
    "mime_type": "image/jpeg",
    "expires_at": "2025-11-25T12:00:00Z"
  }
}
```

**错误码**:
- `400`: 文件类型不支持
- `413`: 文件过大
- `401`: 未授权
- `500`: 服务器错误

#### 5.1.2 批量上传附件

```
POST /api/upload/batch
```

**请求**:
```
files[]: <binary>[]
type: attachment
```

**响应**:
```json
{
  "success": true,
  "data": {
    "uploaded": [
      {
        "file_id": "f_abc123",
        "url": "https://cdn.example.com/temp/.../file1.pdf",
        "filename": "file1.pdf",
        "size": 2048576
      },
      {
        "file_id": "f_def456",
        "url": "https://cdn.example.com/temp/.../file2.docx",
        "filename": "file2.docx",
        "size": 1024000
      }
    ],
    "failed": []
  }
}
```

### 5.2 内容管理相关

#### 5.2.1 创建作业

```
POST /api/assignments
```

**请求**:
```json
{
  "course_id": "c_123",
  "title": "作业标题",
  "content": "<p>HTML 内容...</p>",
  "attachment_ids": ["f_abc123", "f_def456"]
}
```

**响应**:
```json
{
  "success": true,
  "data": {
    "id": "a_789",
    "created_at": "2025-11-24T10:00:00Z",
    "permanent_urls": {
      "content_images": [
        "https://cdn.example.com/assignments/2025/11/24/img1.jpg"
      ],
      "attachments": [
        {
          "file_id": "att_123",
          "url": "https://cdn.example.com/assignments/2025/11/24/file1.pdf",
          "filename": "file1.pdf"
        }
      ]
    }
  }
}
```

#### 5.2.2 获取作业详情

```
GET /api/assignments/{assignment_id}
```

**响应**:
```json
{
  "success": true,
  "data": {
    "id": "a_789",
    "title": "作业标题",
    "content": "<p>HTML 内容...</p>",
    "attachments": [
      {
        "id": "att_123",
        "filename": "file1.pdf",
        "url": "https://cdn.example.com/assignments/.../file1.pdf",
        "size": 2048576,
        "mime_type": "application/pdf"
      }
    ],
    "created_at": "2025-11-24T10:00:00Z",
    "updated_at": "2025-11-24T10:00:00Z"
  }
}
```

---

## 6. 数据模型

### 6.1 数据库表设计

#### 6.1.1 temp_files (临时文件表)

```sql
CREATE TABLE temp_files (
    id BIGINT PRIMARY KEY AUTO_INCREMENT,
    file_id VARCHAR(64) UNIQUE NOT NULL COMMENT '文件唯一标识',
    user_id BIGINT NOT NULL COMMENT '上传用户ID',
    filename VARCHAR(255) NOT NULL COMMENT '原始文件名',
    path VARCHAR(512) NOT NULL COMMENT 'OSS 存储路径',
    size BIGINT NOT NULL COMMENT '文件大小(字节)',
    mime_type VARCHAR(128) COMMENT 'MIME类型',
    type ENUM('image', 'video', 'audio', 'document', 'attachment') NOT NULL,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    expires_at TIMESTAMP NOT NULL COMMENT '过期时间(24小时后)',

    INDEX idx_user_id (user_id),
    INDEX idx_expires_at (expires_at),
    INDEX idx_file_id (file_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='临时文件表';
```

#### 6.1.2 attachments (正式附件表)

```sql
CREATE TABLE attachments (
    id BIGINT PRIMARY KEY AUTO_INCREMENT,
    file_id VARCHAR(64) UNIQUE NOT NULL COMMENT '文件唯一标识',
    user_id BIGINT NOT NULL COMMENT '上传用户ID',
    filename VARCHAR(255) NOT NULL COMMENT '文件名',
    path VARCHAR(512) NOT NULL COMMENT 'OSS 存储路径',
    url VARCHAR(1024) NOT NULL COMMENT 'CDN URL',
    size BIGINT NOT NULL COMMENT '文件大小(字节)',
    mime_type VARCHAR(128) COMMENT 'MIME类型',
    type ENUM('image', 'video', 'audio', 'document', 'attachment') NOT NULL,

    -- 关联信息
    related_type ENUM('assignment', 'feedback', 'discussion') COMMENT '关联类型',
    related_id BIGINT COMMENT '关联对象ID',

    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,

    INDEX idx_user_id (user_id),
    INDEX idx_related (related_type, related_id),
    INDEX idx_file_id (file_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='正式附件表';
```

#### 6.1.3 assignments (作业表)

```sql
CREATE TABLE assignments (
    id BIGINT PRIMARY KEY AUTO_INCREMENT,
    user_id BIGINT NOT NULL COMMENT '学生ID',
    course_id BIGINT NOT NULL COMMENT '课程ID',
    lesson_id BIGINT COMMENT '课时ID',

    title VARCHAR(255) NOT NULL COMMENT '作业标题',
    content TEXT COMMENT '作业内容(HTML)',

    status ENUM('draft', 'submitted', 'grading', 'graded') NOT NULL DEFAULT 'draft',
    score INT COMMENT '分数',
    feedback TEXT COMMENT '教师反馈',

    submitted_at TIMESTAMP COMMENT '提交时间',
    graded_at TIMESTAMP COMMENT '批改时间',
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,

    INDEX idx_user_id (user_id),
    INDEX idx_course_id (course_id),
    INDEX idx_status (status)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='作业表';
```

### 6.2 实体模型 (Dart)

#### 6.2.1 Attachment Entity

**文件**: `lib/shared/domain/entities/attachment.dart`

```dart
import 'package:equatable/equatable.dart';

class Attachment extends Equatable {
  const Attachment({
    required this.id,
    required this.filename,
    required this.fullpath,
    required this.md5,
    required this.size,
    this.mimeType,
    this.url,
  });

  final String id;
  final String filename;
  final String fullpath;  // OSS 路径
  final String md5;
  final int size;         // 字节
  final String? mimeType;
  final String? url;      // CDN URL（可选，前端自行拼接）

  @override
  List<Object?> get props => [id, filename, fullpath, md5, size, mimeType, url];

  /// 获取文件扩展名
  String get extension {
    return filename.split('.').last.toLowerCase();
  }

  /// 判断是否为图片
  bool get isImage {
    const imageExts = ['jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp'];
    return imageExts.contains(extension);
  }

  /// 判断是否为 PDF
  bool get isPdf => extension == 'pdf';

  /// 判断是否为视频
  bool get isVideo {
    const videoExts = ['mp4', 'avi', 'mov', 'mkv', 'webm'];
    return videoExts.contains(extension);
  }

  /// 判断是否为音频
  bool get isAudio {
    const audioExts = ['mp3', 'm4a', 'wav', 'aac', 'ogg'];
    return audioExts.contains(extension);
  }

  /// 格式化文件大小
  String get formattedSize {
    if (size < 1024) return '$size B';
    if (size < 1024 * 1024) return '${(size / 1024).toStringAsFixed(1)} KB';
    if (size < 1024 * 1024 * 1024) {
      return '${(size / (1024 * 1024)).toStringAsFixed(2)} MB';
    }
    return '${(size / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }
}
```

---

## 7. 前端组件

### 7.1 组件清单

| 组件 | 路径 | 功能 | 状态 |
|------|------|------|------|
| HtmlContentWidget | `lib/shared/widgets/content/html_content_widget.dart` | HTML 内容渲染 | ✅ 已完成 |
| VideoPlayerWidget | `lib/shared/widgets/media/video_player_widget.dart` | 视频播放 | ✅ 已完成 |
| AudioPlayerWidget | `lib/shared/widgets/media/audio_player_widget.dart` | 音频播放 | ✅ 已完成 |
| PdfViewerWidget | `lib/shared/widgets/media/pdf_viewer_widget.dart` | PDF 查看 | ✅ 已完成 |
| AttachmentViewerPage | `lib/shared/widgets/media/attachment_viewer_page.dart` | 附件全屏预览 | ✅ 已完成 |
| RichTextEditorWidget | `lib/shared/widgets/editor/rich_text_editor_widget.dart` | 富文本编辑 | 📋 待实现 |
| AttachmentUploadWidget | `lib/shared/widgets/upload/attachment_upload_widget.dart` | 附件上传 | 📋 待实现 |
| MultiImageUploadWidget | `lib/shared/widgets/upload/multi_image_upload_widget.dart` | 多图上传 | 📋 待实现 |

### 7.2 组件使用示例

#### 7.2.1 查看课程内容

```dart
class LessonDetailPage extends StatelessWidget {
  final LessonDetail lesson;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(lesson.title)),
      body: SingleChildScrollView(
        child: Column(
          children: [
            // 视频（录播课）
            if (lesson.lessonType == LessonType.video && lesson.videoUrl != null)
              VideoPlayerWidget(
                videoUrl: lesson.videoUrl!,
                autoPlay: false,
                onProgressChanged: (position) {
                  // 保存观看进度
                },
              ),

            // HTML 内容
            if (lesson.content != null && lesson.content!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.all(16),
                child: HtmlContentWidget(
                  content: lesson.content!,
                  onImageTap: (url, context) {
                    // 点击图片全屏查看
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => AttachmentViewerPage(
                          url: url!,
                          filename: '图片',
                        ),
                      ),
                    );
                  },
                ),
              ),

            // 附件列表
            if (lesson.attachments.isNotEmpty)
              ...lesson.attachments.map((attachment) {
                return ListTile(
                  leading: Icon(_getFileIcon(attachment)),
                  title: Text(attachment.filename),
                  subtitle: Text(attachment.formattedSize),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => AttachmentViewerPage(
                          url: attachment.fullpath,
                          filename: attachment.filename,
                          fileSize: attachment.size,
                        ),
                      ),
                    );
                  },
                );
              }),
          ],
        ),
      ),
    );
  }

  IconData _getFileIcon(Attachment attachment) {
    if (attachment.isPdf) return Icons.picture_as_pdf;
    if (attachment.isVideo) return Icons.video_file;
    if (attachment.isAudio) return Icons.audio_file;
    if (attachment.isImage) return Icons.image;
    return Icons.insert_drive_file;
  }
}
```

---

## 8. 安全考虑

### 8.1 文件上传安全

#### 8.1.1 前端验证

```dart
class FileValidator {
  /// 验证文件类型
  static bool validateFileType(File file, List<String> allowedExtensions) {
    final ext = file.path.split('.').last.toLowerCase();
    return allowedExtensions.contains(ext);
  }

  /// 验证文件大小
  static Future<bool> validateFileSize(File file, int maxSizeInBytes) async {
    final size = await file.length();
    return size <= maxSizeInBytes;
  }

  /// 验证图片文件（前端）
  static Future<bool> validateImage(File file) async {
    // 1. 扩展名检查
    if (!validateFileType(file, ['jpg', 'jpeg', 'png', 'gif', 'webp'])) {
      return false;
    }

    // 2. 大小检查 (5MB)
    if (!await validateFileSize(file, 5 * 1024 * 1024)) {
      return false;
    }

    // 3. 真实格式检查（读取文件头）
    final bytes = await file.readAsBytes();
    if (bytes.length < 4) return false;

    // JPEG: FF D8 FF
    if (bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF) {
      return true;
    }

    // PNG: 89 50 4E 47
    if (bytes[0] == 0x89 && bytes[1] == 0x50 &&
        bytes[2] == 0x4E && bytes[3] == 0x47) {
      return true;
    }

    // GIF: 47 49 46
    if (bytes[0] == 0x47 && bytes[1] == 0x49 && bytes[2] == 0x46) {
      return true;
    }

    return false;
  }
}
```

#### 8.1.2 后端安全措施

```python
# 文件上传安全配置
UPLOAD_CONFIG = {
    'image': {
        'allowed_extensions': ['jpg', 'jpeg', 'png', 'gif', 'webp'],
        'max_size': 5 * 1024 * 1024,  # 5MB
        'magic_numbers': {
            'jpg': b'\xFF\xD8\xFF',
            'png': b'\x89\x50\x4E\x47',
            'gif': b'\x47\x49\x46',
        }
    },
    'video': {
        'allowed_extensions': ['mp4', 'avi', 'mov', 'mkv'],
        'max_size': 100 * 1024 * 1024,  # 100MB
    },
    'document': {
        'allowed_extensions': ['pdf', 'doc', 'docx', 'xls', 'xlsx', 'ppt', 'pptx'],
        'max_size': 50 * 1024 * 1024,  # 50MB
    },
}

async def validate_upload_file(file: UploadFile, file_type: str) -> None:
    """验证上传文件"""
    config = UPLOAD_CONFIG.get(file_type)
    if not config:
        raise HTTPException(400, "不支持的文件类型")

    # 1. 扩展名检查
    ext = file.filename.split('.')[-1].lower()
    if ext not in config['allowed_extensions']:
        raise HTTPException(400, f"不支持的文件格式: {ext}")

    # 2. 大小检查
    file.file.seek(0, 2)  # 移动到文件末尾
    size = file.file.tell()
    file.file.seek(0)  # 重置到开头

    if size > config['max_size']:
        max_mb = config['max_size'] / (1024 * 1024)
        raise HTTPException(413, f"文件过大，最大允许 {max_mb} MB")

    # 3. 真实格式检查（魔数检查）
    if 'magic_numbers' in config:
        header = await file.read(8)
        file.file.seek(0)

        valid = False
        for magic in config['magic_numbers'].values():
            if header.startswith(magic):
                valid = True
                break

        if not valid:
            raise HTTPException(400, "文件格式不匹配，可能被篡改")

    # 4. 病毒扫描（可选，使用 ClamAV）
    # await scan_virus(file)
```

### 8.2 防盗链

```python
# CDN 防盗链配置
def generate_signed_url(path: str, expires_in: int = 3600) -> str:
    """生成带签名的 URL"""
    expires_at = int(time.time()) + expires_in

    # 生成签名
    data = f"{path}{expires_at}{SECRET_KEY}"
    signature = hashlib.md5(data.encode()).hexdigest()

    # 拼接 URL
    base_url = f"{CDN_BASE_URL}/{path}"
    return f"{base_url}?expires={expires_at}&sign={signature}"

# 验证签名（CDN 回调）
def verify_signature(path: str, expires: int, sign: str) -> bool:
    """验证 URL 签名"""
    if int(time.time()) > expires:
        return False  # 已过期

    expected_sign = hashlib.md5(
        f"{path}{expires}{SECRET_KEY}".encode()
    ).hexdigest()

    return sign == expected_sign
```

### 8.3 XSS 防护

```dart
// 前端 HTML 内容清理
class HtmlSanitizer {
  /// 清理 HTML，移除危险标签和属性
  static String sanitize(String html) {
    // 允许的标签
    const allowedTags = [
      'p', 'br', 'span', 'div', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6',
      'strong', 'em', 'u', 's', 'blockquote', 'code', 'pre',
      'ul', 'ol', 'li', 'a', 'img', 'table', 'thead', 'tbody', 'tr', 'th', 'td',
    ];

    // 允许的属性
    const allowedAttrs = {
      'a': ['href', 'title', 'target'],
      'img': ['src', 'alt', 'width', 'height'],
      'table': ['border', 'cellpadding', 'cellspacing'],
      '*': ['class', 'style'],  // 所有标签允许的通用属性
    };

    // 使用 html 包解析和清理
    final document = html_parser.parse(html);
    _cleanNode(document.body, allowedTags, allowedAttrs);

    return document.body?.innerHtml ?? '';
  }

  static void _cleanNode(
    html_dom.Element? node,
    List<String> allowedTags,
    Map<String, List<String>> allowedAttrs,
  ) {
    if (node == null) return;

    final nodesToRemove = <html_dom.Node>[];

    for (final child in node.nodes) {
      if (child is html_dom.Element) {
        // 检查标签是否允许
        if (!allowedTags.contains(child.localName?.toLowerCase())) {
          nodesToRemove.add(child);
          continue;
        }

        // 清理属性
        final tagAttrs = allowedAttrs[child.localName] ?? [];
        final globalAttrs = allowedAttrs['*'] ?? [];
        final allowed = {...tagAttrs, ...globalAttrs};

        child.attributes.removeWhere((key, value) => !allowed.contains(key));

        // 递归清理子节点
        _cleanNode(child, allowedTags, allowedAttrs);
      }
    }

    // 移除不允许的节点
    for (final node in nodesToRemove) {
      node.remove();
    }
  }
}
```

---

## 9. 性能优化

### 9.1 图片优化

#### 9.1.1 前端压缩

```dart
import 'package:flutter_image_compress/flutter_image_compress.dart';

class ImageOptimizer {
  /// 智能压缩图片
  static Future<File> compress(File imageFile) async {
    final fileSize = await imageFile.length();

    // 小于 500KB 的图片不压缩
    if (fileSize < 500 * 1024) {
      return imageFile;
    }

    // 计算目标尺寸
    int targetWidth = 1920;
    int targetHeight = 1080;
    int quality = 85;

    // 超大图片降低尺寸和质量
    if (fileSize > 5 * 1024 * 1024) {
      targetWidth = 1280;
      targetHeight = 720;
      quality = 75;
    }

    final result = await FlutterImageCompress.compressAndGetFile(
      imageFile.absolute.path,
      '${imageFile.path}_compressed.jpg',
      quality: quality,
      minWidth: targetWidth,
      minHeight: targetHeight,
      format: CompressFormat.jpeg,
    );

    return result ?? imageFile;
  }

  /// 生成缩略图
  static Future<File> generateThumbnail(File imageFile) async {
    final result = await FlutterImageCompress.compressAndGetFile(
      imageFile.absolute.path,
      '${imageFile.path}_thumb.jpg',
      quality: 70,
      minWidth: 300,
      minHeight: 300,
      format: CompressFormat.jpeg,
    );

    return result ?? imageFile;
  }
}
```

#### 9.1.2 后端图片处理

```python
from PIL import Image
import io

class ImageProcessor:
    @staticmethod
    def optimize_image(image_bytes: bytes, max_size: int = 1920) -> bytes:
        """优化图片"""
        img = Image.open(io.BytesIO(image_bytes))

        # 转换为 RGB（移除 Alpha 通道）
        if img.mode in ('RGBA', 'LA', 'P'):
            background = Image.new('RGB', img.size, (255, 255, 255))
            if img.mode == 'P':
                img = img.convert('RGBA')
            background.paste(img, mask=img.split()[-1])
            img = background

        # 缩放
        if max(img.size) > max_size:
            img.thumbnail((max_size, max_size), Image.LANCZOS)

        # 保存为 JPEG
        output = io.BytesIO()
        img.save(output, format='JPEG', quality=85, optimize=True)
        return output.getvalue()

    @staticmethod
    def generate_thumbnail(image_bytes: bytes, size: int = 300) -> bytes:
        """生成缩略图"""
        img = Image.open(io.BytesIO(image_bytes))
        img.thumbnail((size, size), Image.LANCZOS)

        output = io.BytesIO()
        img.save(output, format='JPEG', quality=70)
        return output.getvalue()

    @staticmethod
    async def convert_to_webp(image_bytes: bytes) -> bytes:
        """转换为 WebP 格式（更小体积）"""
        img = Image.open(io.BytesIO(image_bytes))

        output = io.BytesIO()
        img.save(output, format='WEBP', quality=85)
        return output.getvalue()
```

### 9.2 CDN 加速

```python
# CDN 配置
CDN_CONFIG = {
    'provider': 'aliyun',  # 阿里云 OSS + CDN
    'bucket': 'arise-edx-files',
    'domain': 'https://cdn.arise-edx.com',

    # 缓存策略
    'cache_control': {
        'temp': 'max-age=3600',           # 临时文件缓存 1 小时
        'permanent': 'max-age=31536000',  # 正式文件缓存 1 年
        'static': 'max-age=31536000',     # 静态资源缓存 1 年
    },

    # 图片处理参数（OSS 图片处理）
    'image_process': {
        'thumbnail': '?x-oss-process=image/resize,w_300,h_300',
        'medium': '?x-oss-process=image/resize,w_800,h_800',
        'large': '?x-oss-process=image/resize,w_1920,h_1920',
        'webp': '?x-oss-process=image/format,webp',
    }
}

def get_cdn_url(path: str, process: str = None) -> str:
    """获取 CDN URL"""
    base_url = f"{CDN_CONFIG['domain']}/{path}"

    if process and process in CDN_CONFIG['image_process']:
        return base_url + CDN_CONFIG['image_process'][process]

    return base_url
```

### 9.3 懒加载

```dart
// 图片懒加载
class LazyLoadImage extends StatelessWidget {
  final String imageUrl;
  final double? width;
  final double? height;

  const LazyLoadImage({
    super.key,
    required this.imageUrl,
    this.width,
    this.height,
  });

  @override
  Widget build(BuildContext context) {
    return CachedNetworkImage(
      imageUrl: imageUrl,
      width: width,
      height: height,
      fit: BoxFit.cover,

      // 占位符
      placeholder: (context, url) => Container(
        color: Colors.grey.shade200,
        child: const Center(
          child: CircularProgressIndicator(),
        ),
      ),

      // 错误占位符
      errorWidget: (context, url, error) => Container(
        color: Colors.grey.shade200,
        child: const Icon(Icons.broken_image),
      ),

      // 缓存配置
      cacheManager: CacheManager(
        Config(
          'customCacheKey',
          stalePeriod: const Duration(days: 7),  // 缓存 7 天
          maxNrOfCacheObjects: 200,
        ),
      ),

      // 淡入效果
      fadeInDuration: const Duration(milliseconds: 200),
    );
  }
}
```

---

## 10. 测试方案

### 10.1 单元测试

#### 10.1.1 文件验证测试

```dart
// test/shared/utils/file_validator_test.dart
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('FileValidator Tests', () {
    test('应该正确验证图片扩展名', () {
      expect(
        FileValidator.validateFileType(
          File('test.jpg'),
          ['jpg', 'png'],
        ),
        true,
      );

      expect(
        FileValidator.validateFileType(
          File('test.exe'),
          ['jpg', 'png'],
        ),
        false,
      );
    });

    test('应该正确验证文件大小', () async {
      // 创建测试文件
      final testFile = File('test_small.txt');
      await testFile.writeAsString('small content');

      expect(
        await FileValidator.validateFileSize(testFile, 1024),
        true,
      );

      await testFile.delete();
    });
  });
}
```

#### 10.1.2 HTML 清理测试

```dart
// test/shared/utils/html_sanitizer_test.dart
void main() {
  group('HtmlSanitizer Tests', () {
    test('应该移除危险的 script 标签', () {
      final input = '<p>Hello</p><script>alert("XSS")</script>';
      final output = HtmlSanitizer.sanitize(input);

      expect(output.contains('<script>'), false);
      expect(output.contains('<p>Hello</p>'), true);
    });

    test('应该保留安全的 HTML 标签', () {
      final input = '<p>Hello <strong>World</strong></p>';
      final output = HtmlSanitizer.sanitize(input);

      expect(output, equals(input));
    });

    test('应该移除危险的属性', () {
      final input = '<a href="javascript:alert()">Click</a>';
      final output = HtmlSanitizer.sanitize(input);

      expect(output.contains('javascript:'), false);
    });
  });
}
```

### 10.2 集成测试

```dart
// integration_test/content_management_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  group('内容管理集成测试', () {
    testWidgets('应该能够创建并提交作业', (tester) async {
      // 1. 启动应用
      await tester.pumpWidget(MyApp());
      await tester.pumpAndSettle();

      // 2. 导航到创建作业页
      await tester.tap(find.text('新建作业'));
      await tester.pumpAndSettle();

      // 3. 输入内容
      await tester.enterText(
        find.byType(HtmlEditor),
        '<p>这是作业内容</p>',
      );

      // 4. 上传附件
      await tester.tap(find.byIcon(Icons.attach_file));
      await tester.pumpAndSettle();
      // ... 选择文件

      // 5. 提交
      await tester.tap(find.text('提交作业'));
      await tester.pumpAndSettle();

      // 6. 验证成功
      expect(find.text('提交成功'), findsOneWidget);
    });

    testWidgets('应该能够预览多种媒体类型', (tester) async {
      // 测试图片、PDF、视频、音频预览
      // ...
    });
  });
}
```

### 10.3 性能测试

```dart
// test/performance/upload_performance_test.dart
void main() {
  test('上传 10MB 文件应该在 30 秒内完成', () async {
    final stopwatch = Stopwatch()..start();

    // 创建 10MB 测试文件
    final testFile = await _createTestFile(10 * 1024 * 1024);

    // 上传
    final uploadService = UploadService(Dio());
    await uploadService.uploadAttachment(testFile);

    stopwatch.stop();

    expect(stopwatch.elapsed.inSeconds, lessThan(30));

    await testFile.delete();
  });
}
```

---

## 11. 部署方案

### 11.1 OSS 配置

#### 11.1.1 阿里云 OSS

```bash
# 创建 Bucket
aliyun oss mb oss://arise-edx-files

# 配置跨域
aliyun oss cors-put --bucket arise-edx-files --cors-file cors.json

# cors.json
{
  "CORSRule": [
    {
      "AllowedOrigin": ["https://arise-edx.com"],
      "AllowedMethod": ["GET", "POST", "PUT"],
      "AllowedHeader": ["*"],
      "MaxAgeSeconds": 3600
    }
  ]
}

# 配置生命周期规则（自动清理临时文件）
aliyun oss lifecycle-put --bucket arise-edx-files --lifecycle-file lifecycle.json

# lifecycle.json
{
  "Rule": [
    {
      "ID": "cleanup-temp-files",
      "Prefix": "temp/",
      "Status": "Enabled",
      "Expiration": {
        "Days": 1
      }
    }
  ]
}
```

#### 11.1.2 CDN 配置

```bash
# 配置 CDN 加速
aliyun cdn add --domain cdn.arise-edx.com --source arise-edx-files.oss-cn-hangzhou.aliyuncs.com

# 配置缓存规则
aliyun cdn cache-config --domain cdn.arise-edx.com \
  --path /temp/* --ttl 3600 \
  --path /assignments/* --ttl 31536000 \
  --path /static/* --ttl 31536000
```

### 11.2 环境变量

```bash
# .env
# OSS 配置
OSS_ENDPOINT=oss-cn-hangzhou.aliyuncs.com
OSS_ACCESS_KEY_ID=your_access_key
OSS_ACCESS_KEY_SECRET=your_secret
OSS_BUCKET=arise-edx-files

# CDN 配置
CDN_DOMAIN=https://cdn.arise-edx.com

# 文件上传限制
MAX_IMAGE_SIZE=5242880       # 5MB
MAX_VIDEO_SIZE=104857600     # 100MB
MAX_DOCUMENT_SIZE=52428800   # 50MB

# 安全配置
UPLOAD_SECRET_KEY=your_secret_key_here
TEMP_FILE_EXPIRY_HOURS=24
```

### 11.3 Nginx 配置

```nginx
# 文件上传大小限制
client_max_body_size 100M;

# 代理上传接口
location /api/upload/ {
    proxy_pass http://backend:8000;
    proxy_http_version 1.1;

    # 上传进度支持
    proxy_request_buffering off;

    # 超时设置
    proxy_connect_timeout 300;
    proxy_send_timeout 300;
    proxy_read_timeout 300;

    # 请求头
    proxy_set_header Host $host;
    proxy_set_header X-Real-IP $remote_addr;
    proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
}

# 静态资源缓存
location ~* \.(jpg|jpeg|png|gif|webp|pdf|mp4)$ {
    expires 1y;
    add_header Cache-Control "public, immutable";
}
```

---

## 12. 监控维护

### 12.1 监控指标

| 指标 | 阈值 | 告警方式 |
|------|------|----------|
| 上传成功率 | < 95% | 钉钉/邮件 |
| 上传平均耗时 | > 10秒 | 钉钉 |
| OSS 存储空间 | > 80% | 邮件 |
| 临时文件数量 | > 10000 | 钉钉 |
| CDN 流量异常 | 突增 50% | 短信 |

### 12.2 日志记录

```python
import logging
from pythonjsonlogger import jsonlogger

# 结构化日志
logger = logging.getLogger()
handler = logging.StreamHandler()
formatter = jsonlogger.JsonFormatter()
handler.setFormatter(formatter)
logger.addHandler(handler)

# 记录上传日志
logger.info("file_uploaded", extra={
    "user_id": user.id,
    "file_id": file_id,
    "filename": filename,
    "size": file_size,
    "type": file_type,
    "duration_ms": upload_duration,
    "success": True
})

# 记录错误日志
logger.error("upload_failed", extra={
    "user_id": user.id,
    "filename": filename,
    "error": str(e),
    "traceback": traceback.format_exc()
})
```

### 12.3 定期维护任务

```python
from apscheduler.schedulers.asyncio import AsyncIOScheduler

scheduler = AsyncIOScheduler()

# 每小时清理过期临时文件
@scheduler.scheduled_job('cron', hour='*')
async def cleanup_temp_files():
    # 见 4.4 定时清理任务
    pass

# 每天统计存储使用情况
@scheduler.scheduled_job('cron', hour=2)
async def storage_statistics():
    stats = {
        'total_size': calculate_total_size(),
        'temp_size': calculate_temp_size(),
        'permanent_size': calculate_permanent_size(),
        'file_count': count_files(),
    }

    logger.info("storage_stats", extra=stats)

    # 发送到监控系统
    send_to_prometheus(stats)

# 每周生成使用报告
@scheduler.scheduled_job('cron', day_of_week='mon', hour=9)
async def weekly_report():
    report = generate_usage_report(days=7)
    send_email(to='admin@arise-edx.com', subject='Weekly Usage Report', body=report)
```

---

## 13. FAQ

### Q1: 为什么选择"先上传后插入"而不是 Base64？

**答**:
1. **性能**: Base64 会增加 33% 体积，HTML 过大影响传输和解析
2. **缓存**: 图片 URL 可以利用 CDN 和浏览器缓存，Base64 不行
3. **复用**: 同一图片在不同地方使用时，URL 只需存一次
4. **管理**: 独立的图片文件便于管理、备份、CDN 加速

### Q2: 临时文件为什么是 24 小时而不是更短？

**答**:
1. 用户可能花较长时间编辑内容
2. 网络不稳定时可能需要多次重试
3. 24 小时是常见的临时文件过期时间（参考 AWS S3）
4. 定时清理任务每小时执行一次，足够及时

### Q3: 如何处理用户上传了敏感内容？

**答**:
1. **内容审核**: 集成阿里云内容安全 API，自动检测违规内容
2. **人工审核**: 教师/管理员可举报不当内容
3. **黑名单**: 违规用户限制上传权限
4. **日志审计**: 记录所有上传操作，便于追溯

```python
# 集成内容安全 API
from aliyunsdkgreen.request.v20180509 import ImageSyncScanRequest

async def scan_image_content(image_url: str) -> bool:
    """扫描图片内容是否合规"""
    request = ImageSyncScanRequest.ImageSyncScanRequest()
    request.set_accept_format('JSON')

    task = {
        "dataId": str(uuid.uuid4()),
        "url": image_url,
        "time": int(time.time() * 1000)
    }

    response = client.do_action_with_exception(request)
    result = json.loads(response)

    # 返回是否通过审核
    return result['data'][0]['results'][0]['suggestion'] == 'pass'
```

### Q4: 富文本编辑器在移动端体验不好怎么办？

**答**:
1. **响应式设计**: 工具栏在移动端收起，点击展开
2. **简化版编辑器**: 移动端只提供基础功能（加粗、列表、图片）
3. **原生输入**: 对于简单文本，可以用原生 TextField
4. **PC 端编辑**: 提示用户在 PC 端获得更好体验

### Q5: 如何防止恶意上传大量文件？

**答**:
1. **限流**: 每个用户每小时最多上传 100 个文件
2. **总量限制**: 每个用户总存储空间限制（如 1GB）
3. **速率限制**: 上传接口限制 QPS
4. **异常检测**: 短时间大量上传触发告警

```python
from slowapi import Limiter
from slowapi.util import get_remote_address

limiter = Limiter(key_func=get_remote_address)

@app.post("/api/upload/temp")
@limiter.limit("100/hour")  # 每小时 100 次
async def upload_temp_file(...):
    # 检查用户存储配额
    user_storage = calculate_user_storage(user.id)
    if user_storage > USER_STORAGE_LIMIT:
        raise HTTPException(429, "存储空间已满，请联系管理员")

    # ... 上传逻辑
```

### Q6: 如何实现视频进度保存？

**答**: 在 `VideoPlayerWidget` 的 `onProgressChanged` 回调中定期保存进度：

```dart
// 使用 Drift 数据库保存进度
class VideoProgressDao extends DatabaseAccessor<AppDatabase> {
  Future<void> saveProgress(String lessonId, Duration position) async {
    await into(videoProgress).insertOnConflictUpdate(
      VideoProgressCompanion(
        lessonId: Value(lessonId),
        position: Value(position.inSeconds),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<Duration?> getProgress(String lessonId) async {
    final progress = await (select(videoProgress)
          ..where((row) => row.lessonId.equals(lessonId)))
        .getSingleOrNull();

    return progress != null
        ? Duration(seconds: progress.position)
        : null;
  }
}

// 在 VideoPlayerWidget 中使用
VideoPlayerWidget(
  videoUrl: videoUrl,
  initialPosition: await videoProgressDao.getProgress(lessonId),
  onProgressChanged: (position) {
    // 每 5 秒保存一次
    if (position.inSeconds % 5 == 0) {
      videoProgressDao.saveProgress(lessonId, position);
    }
  },
)
```

---

## 附录

### A. 依赖版本清单

```yaml
# pubspec.yaml (前端)
dependencies:
  # HTML 处理
  flutter_html: ^3.0.0-beta.2
  html_editor_enhanced: ^2.6.0

  # 媒体播放
  pdfrx: ^2.2.16
  chewie: ^1.8.5
  video_player: ^2.9.2
  just_audio: ^0.9.40
  photo_view: ^0.15.0

  # 文件处理
  file_picker: ^10.3.3
  open_file: ^3.5.9
  flutter_image_compress: ^2.3.0

  # 网络和缓存
  dio: ^5.7.0
  cached_network_image: ^3.4.1

  # 其他
  path_provider: ^2.1.5
  equatable: ^2.0.5
```

```txt
# requirements.txt (后端)
fastapi==0.104.1
uvicorn==0.24.0
python-multipart==0.0.6
pillow==10.1.0
python-magic==0.4.27
beautifulsoup4==4.12.2
apscheduler==3.10.4
aliyun-python-sdk-core==2.14.0
aliyun-python-sdk-green==3.6.9
oss2==2.18.3
```

### B. 相关文档链接

- [HTML Editor Enhanced 文档](https://pub.dev/packages/html_editor_enhanced)
- [pdfrx 文档](https://pub.dev/packages/pdfrx)
- [阿里云 OSS 文档](https://help.aliyun.com/product/31815.html)
- [阿里云内容安全文档](https://help.aliyun.com/product/28449.html)

### C. 变更记录

| 版本 | 日期 | 变更内容 | 维护者 |
|------|------|----------|--------|
| v1.0 | 2025-11-24 | 初始版本，包含完整技术方案 | AriseEdx Team |

---

**文档维护**: 请在每次重大变更后更新此文档。

**联系方式**: dev@arise-edx.com
