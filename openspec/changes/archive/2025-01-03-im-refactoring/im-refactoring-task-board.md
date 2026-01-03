# IM 重构任务看板（双人并行）

**Deadline**: 2025-01-15（21 天）
**团队**: 开发者 A + 开发者 B

---

## 📊 任务分工总览

| 时间段 | 开发者 A | 开发者 B | 协作点 |
|--------|---------|---------|--------|
| **Day 1-2** | Result<T> + 模板 | CI/CD + 文档 | 基础设施验收 |
| **Day 3-9** | 会话管理（5个UseCase） | 媒体预处理（3个UseCase） | 每日代码合并 |
| **Day 10-16** | Provider 重构 + 文档 | 媒体上传核心 + 队列 | Code Review |
| **Day 17-21** | 连接 + 通知（4个UseCase） | 媒体集成 + 测试 | 最终验收 |

---

## 📅 Week 1: Day 1-9

### Day 1-2: 基础设施阶段

#### 开发者 A：Result<T> 和模板
```
[ ] Day 1 上午：设计 Result<T> 接口
    - Success<T> 类
    - Failure<T> 类
    - 扩展方法（whenSuccess, whenFailure）

[ ] Day 1 下午：编写单元测试
    - Success 测试（5 个 case）
    - Failure 测试（5 个 case）
    - 扩展方法测试（3 个 case）
    - 覆盖率 100%

[ ] Day 2 上午：创建 UseCase 模板
    - usecase_template.dart（基础结构）
    - usecase_test_template.dart（测试模板）
    - 注释说明和示例

[ ] Day 2 下午：验收和团队评审
    - 与开发者 B 对齐 Result<T> 用法
    - 确认模板可用
    - 准备明天开始并行开发
```

#### 开发者 B：CI/CD 和文档
```
[ ] Day 1 上午：配置 CI/CD
    - GitHub Actions workflow
    - 自动运行单元测试
    - 生成覆盖率报告

[ ] Day 1 下午：集成覆盖率门禁
    - Codecov 配置
    - 门禁规则：<90% 不允许合并
    - 测试 workflow（用现有代码）

[ ] Day 2 上午：Feature Flag 调研
    - Firebase Remote Config 集成方案
    - 灰度发布流程设计
    - 准备测试环境

[ ] Day 2 下午：编写架构文档
    - docs/architecture/usecase_guidelines.md
    - Result<T> 用法说明
    - UseCase 开发规范
```

**协作点**:
- Day 2 下午 5 点：联合验收基础设施
- 确认明天可以开始并行开发

---

### Day 3-9: 第一轮并行

#### 开发者 A：会话管理 - 简单操作（5 个 UseCase）

```
[ ] Day 3: PinConversationUseCase
    上午：
      - 创建 UseCase 文件（使用模板）
      - 实现业务规则（最多置顶 5 个）
      - 注入 ConversationRepository
    下午：
      - 编写单元测试（8 个 case）
        · 成功置顶
        · 已置顶（幂等）
        · 会话不存在
        · 达到置顶上限
      - 覆盖率检查（>90%）
    晚上：
      - 代码合并（feature/refactor-conversation-usecases）

[ ] Day 4: UnpinConversationUseCase
    上午：
      - 实现 UseCase
      - 单元测试（6 个 case）
    下午：
      - 修改 conversation_list_page.dart
      - 集成测试（置顶 → 取消 → 再置顶）
      - UI 手动测试
    晚上：
      - 代码合并

[ ] Day 5-6: ToggleMuteConversationUseCase
    Day 5 上午：
      - 实现 UseCase
      - 单元测试（5 个 case）
    Day 5 下午：
      - 修改 conversation_list_page.dart（右滑菜单）
      - 集成测试
    Day 6 全天：
      - Bug 修复和优化
      - 端到端测试（置顶 + 免打扰组合）
      - 代码合并

[ ] Day 7: MarkConversationAsReadUseCase
    上午：
      - 实现 UseCase
      - 单元测试（4 个 case）
    下午：
      - 修改 chat_detail_page.dart
      - 集成测试（打开会话 → 未读数清零）
    晚上：
      - 代码合并

[ ] Day 8-9: DeleteConversationUseCase
    Day 8 上午：
      - 实现 UseCase（含删除消息逻辑）
      - 单元测试（6 个 case）
    Day 8 下午：
      - 修改 chat_settings_page.dart
      - 集成测试
    Day 9 全天：
      - 端到端测试（删除会话 + 消息 + 刷新）
      - 验证数据库清理正确
      - 代码合并
      - Week 1 总结文档
```

---

#### 开发者 B：媒体上传 - 预处理（3 个 UseCase）

```
[ ] Day 3-5: ValidateMediaFileUseCase
    Day 3 上午：
      - 实现文件存在性检查
      - 实现路径安全性验证
    Day 3 下午：
      - 实现 Magic Bytes 校验
        · JPEG: FF D8 FF
        · PNG: 89 50 4E 47
        · MP4: 00 00 00 XX 66 74 79 70
      - 单元测试（存在性测试 3 个 case）
    Day 4 全天：
      - 实现格式校验（MIME type）
      - 实现大小限制校验
      - 单元测试（格式和大小测试 10 个 case）
    Day 5 全天：
      - Mock 测试
        · 文件不存在
        · 格式错误（伪造扩展名）
        · 超大文件（>100MB）
        · 空文件
      - 覆盖率检查（>95%）
      - 代码合并

[ ] Day 6-7: CompressImageUseCase
    Day 6 上午：
      - 集成 ImageProcessor
      - 实现压缩策略
        · 原图 >2MB → 压缩到 <1MB
        · 质量 85%
        · 保留 EXIF（可选）
    Day 6 下午：
      - 单元测试（5 个 case）
      - 性能测试（压缩时间 <3s）
    Day 7 全天：
      - 实际图片测试（10 张不同尺寸）
      - 验证压缩质量可接受
      - 代码合并

[ ] Day 8-9: GenerateThumbnailUseCase
    Day 8 上午：
      - 实现缩略图生成（200x200）
      - 保持宽高比
    Day 8 下午：
      - 单元测试（4 个 case）
      - 集成测试（图片 + 视频）
    Day 9 全天：
      - 视频缩略图测试
      - 性能测试（生成时间 <2s）
      - 代码合并
      - Week 1 总结文档
```

**协作点**:
- 每天下午 6 点前合并代码
- 每天下午 5 点互相 Review（30 分钟）
- Day 9 晚上：Week 1 复盘会议（1 小时）

---

## 📅 Week 2: Day 10-16

### Day 10-16: 第二轮并行

#### 开发者 A：Provider 重构 + 文档

```
[ ] Day 10-11: 创建 UseCase Providers
    Day 10 上午：
      - conversation_provider.dart 添加 Provider
        · pinConversationUseCaseProvider
        · unpinConversationUseCaseProvider
        · toggleMuteConversationUseCaseProvider
    Day 10 下午：
      - 添加剩余 Provider
        · markConversationAsReadUseCaseProvider
        · deleteConversationUseCaseProvider
      - 依赖注入配置
    Day 11 全天：
      - 修改所有调用点
        · conversation_list_page.dart
        · chat_detail_page.dart
        · chat_settings_page.dart
      - 移除旧的直接 Repository 调用
      - 编译检查（无警告）

[ ] Day 12-13: 集成测试 + Bug 修复
    Day 12 全天：
      - 端到端测试（完整流程）
        1. 打开会话列表
        2. 置顶会话 A
        3. 免打扰会话 B
        4. 打开会话 C → 未读数清零
        5. 删除会话 D → 验证数据库
      - 记录所有发现的 Bug
    Day 13 全天：
      - 修复所有 Bug
      - 重新测试
      - 性能测试（UseCase 调用开销 <1ms）

[ ] Day 14-16: 文档 + Code Review
    Day 14 全天：
      - 编写会话管理文档
        · 每个 UseCase 的用法
        · 业务规则说明
        · 示例代码
      - 准备 Code Review 材料
    Day 15-16：
      - 团队 Code Review（所有成员参与）
      - 处理 Review 反馈
      - 代码优化
      - Week 2 总结文档
```

---

#### 开发者 B：媒体上传核心 + 消息队列

```
[ ] Day 10-13: UploadMediaWithRetryUseCase（核心）
    Day 10 上午：
      - 设计上传接口
      - 注入 HttpUploadService
      - 实现基础上传逻辑
    Day 10 下午：
      - 实现进度回调
      - 实现上传状态更新（数据库）
      - Mock 测试（上传成功）
    Day 11 全天：
      - 实现重试策略
        · 指数退避（1s, 2s, 4s）
        · 最多重试 3 次
        · 网络错误可重试
        · 文件不存在不可重试
      - 单元测试（重试逻辑 8 个 case）
    Day 12 全天：
      - 集成测试（真实上传）
        · 使用测试服务器
        · 测试图片上传（10 次）
        · 测试视频上传（5 次）
        · 测试文件上传（5 次）
      - 成功率统计（>98%）
    Day 13 全天：
      - 模拟网络故障测试
        · 中途断网（验证重试）
        · 服务器 500 错误（验证重试）
        · 服务器 404 错误（不重试）
      - Bug 修复
      - 代码合并

[ ] Day 14-15: RetryFailedUploadUseCase + CancelUploadUseCase
    Day 14 上午：
      - RetryFailedUploadUseCase 实现
      - 查询失败任务（数据库）
      - 调用 UploadMediaWithRetryUseCase
    Day 14 下午：
      - CancelUploadUseCase 实现
      - 取消网络请求（如果正在上传）
      - 清理数据库状态
      - 单元测试（6 个 case）
    Day 15 全天：
      - 集成测试
        · 上传失败 → 手动重试 → 成功
        · 上传中 → 取消 → 验证状态
      - 代码合并

[ ] Day 16: 消息队列 UseCase（快速实现）
    上午：
      - EnqueuePendingSendMessageUseCase
        · 将消息状态改为 pendingSend
        · 持久化到数据库
      - 单元测试（3 个 case）
    下午：
      - RetryPendingSendMessagesUseCase
        · 查询所有 pendingSend 消息
        · 批量发送
        · 更新状态
      - 单元测试（4 个 case）
      - 代码合并
      - Week 2 总结文档
```

**协作点**:
- Day 12 下午：两人同步进度（是否需要互相帮助）
- Day 15 下午：互相 Code Review
- Day 16 晚上：Week 2 复盘会议（1 小时）

---

## 📅 Week 3: Day 17-21（冲刺周）

### Day 17-21: 第三轮并行 + 最终验收

#### 开发者 A：连接管理 + 通知管理

```
[ ] Day 17-18: 连接管理
    Day 17 上午：
      - DisconnectUseCase 实现
        · 断开 XMPP 连接
        · 清理连接状态
        · 发送 Disconnect 事件
      - 单元测试（3 个 case）
    Day 17 下午：
      - ReconnectUseCase 实现
        · 调用 ConnectUseCase
        · 重置重连计数
      - 单元测试（4 个 case）
    Day 18 全天：
      - 修改 ConnectionProvider 使用新 UseCase
      - 集成测试
        · 手动断开 → 重连 → 成功
        · 网络断开 → 自动重连
      - 代码合并

[ ] Day 19-20: 通知管理
    Day 19 上午：
      - ShouldNotifyForMessageUseCase 实现
        · 规则 1：免打扰会话不通知
        · 规则 2：当前打开会话不通知
        · 规则 3：自己发的消息不通知
      - 单元测试（8 个 case）
    Day 19 下午：
      - TriggerLocalNotificationUseCase 实现
        · 调用系统通知 API
        · 格式化通知内容
      - 单元测试（3 个 case）
    Day 20 全天：
      - 集成测试
        · 收到消息 → 判断是否通知 → 触发通知
        · 免打扰会话 → 不通知
        · 打开会话 → 不通知
      - 代码合并

[ ] Day 21: 总结和文档
    上午：
      - 整理所有重构成果
      - 更新架构文档
      - 准备 Deadline 演示材料
    下午：
      - 最终验收测试
      - 准备 Deadline 后的高风险任务计划
      - 团队复盘会议（2 小时）
```

---

#### 开发者 B：媒体上传集成 + 端到端测试

```
[ ] Day 17-19: 拆分 MediaMessageSender
    Day 17 上午：
      - 分析现有 MediaMessageSender（30KB）
      - 标记哪些逻辑迁移到 UseCase
      - 标记哪些逻辑保留（协调）
    Day 17 下午：
      - 迁移图片上传逻辑
        · 调用 ValidateMediaFileUseCase
        · 调用 CompressImageUseCase
        · 调用 GenerateThumbnailUseCase
        · 调用 UploadMediaWithRetryUseCase
      - 删除旧代码
    Day 18 全天：
      - 迁移视频上传逻辑
      - 迁移文件上传逻辑
      - 修改 upload_providers.dart
      - 验证代码量减少（30KB → <10KB）
    Day 19 全天：
      - 集成测试（所有类型）
        · 图片上传完整流程
        · 视频上传完整流程
        · 文件上传完整流程
      - Bug 修复
      - 代码合并

[ ] Day 20-21: 端到端测试 + 最终验收
    Day 20 上午：
      - 测试场景 1：发送图片
        1. 选择图片
        2. 校验通过
        3. 压缩 + 缩略图
        4. 上传成功
        5. 发送 XMPP 消息
        6. 会话列表更新
    Day 20 下午：
      - 测试场景 2：上传失败重试
        1. 断网
        2. 上传失败
        3. 重连
        4. 自动重试
        5. 上传成功
      - 测试场景 3：取消上传
        1. 选择大文件
        2. 上传中途取消
        3. 验证状态清理
    Day 21 上午：
      - 修复所有测试中发现的 Bug
      - 性能测试（上传速度、内存占用）
      - 埋点数据验证（上传成功率 >98%）
    Day 21 下午：
      - 最终验收测试（与开发者 A 一起）
      - 准备 Deadline 演示
      - 团队复盘会议（2 小时）
```

**协作点**:
- Day 18 下午：两人同步进度
- Day 21 上午：联合验收测试
- Day 21 下午：团队复盘会议

---

## ✅ Deadline 验收清单（1月15日）

### 代码交付
- [ ] 17 个新 UseCase（A: 9, B: 8）
- [ ] Result<T> 基础设施
- [ ] 单元测试覆盖率 >90%
- [ ] 所有集成测试通过
- [ ] `MediaMessageSender` 代码量减少 >60%
- [ ] Coordinator 总代码量减少 >30%

### 功能交付
- [ ] 会话管理（置顶/取消/免打扰/标记已读/删除）
- [ ] 媒体上传（校验/压缩/缩略图/上传重试/取消）
- [ ] 消息队列（pendingSend 管理）
- [ ] 连接管理（重连优化）
- [ ] 通知管理（通知规则）

### 质量标准
- [ ] 无 P0 回归 Bug
- [ ] 性能无劣化（UseCase 调用 <1ms）
- [ ] 媒体上传成功率 >98%
- [ ] 所有文档更新

### 团队验收
- [ ] 产品经理验收（功能完整性）
- [ ] 技术负责人验收（代码质量）
- [ ] 团队复盘会议（总结经验教训）

---

## 📈 进度跟踪建议

### 每日更新（开发者自己）
```markdown
## Day X 进度

**完成**:
- [ ] 任务 1
- [ ] 任务 2

**进行中**:
- [ ] 任务 3（预计明天完成）

**阻塞**:
- [ ] 任务 4（等待 XXX）

**明天计划**:
- [ ] ...
```

### 每周总结（团队）
```markdown
## Week X 总结

**完成的 UseCase**: X 个
**单元测试覆盖率**: XX%
**发现的 Bug**: X 个（已修复 X 个）
**代码合并次数**: X 次
**下周重点**: ...
```

---

## 🎯 成功指标

| 指标 | Week 1 目标 | Week 2 目标 | Week 3 目标 | 最终目标 |
|------|-----------|-----------|-----------|---------|
| UseCase 数量 | 8 | 13 | 17 | 17 |
| 测试覆盖率 | >85% | >90% | >90% | >90% |
| 代码合并次数 | >5 | >5 | >4 | >14 |
| Bug 数量 | <3 | <5 | <2 | <10 |
| 延期任务 | 0 | 0 | 0 | 0 |

---

**文档版本**: v1.0
**创建时间**: 2025-12-23
**用途**: 每日任务跟踪和进度可视化
