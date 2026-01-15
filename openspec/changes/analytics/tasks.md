# 数据看板 - 前端任务

> 更新: 2025-01-14
> 范围: 纯前端

---

## Phase 1: 上报基础设施 (P0)

### 1.1 上报服务
- [ ] 创建 `AnalyticsService` 单例
- [ ] 实现批量上报队列（10 条或 30s）
- [ ] 实现事件去重机制（1s 内）
- [ ] 实现离线缓存（SharedPreferences）

### 1.2 网络与生命周期
- [ ] 集成网络状态监听
- [ ] 实现离线数据补报
- [ ] 实现 App 生命周期处理
- [ ] 页面退出时立即上报

---

## Phase 2: 视频观看进度上报 (P0)

### 2.1 进度采集
- [ ] 扩展 `VideoPlayerController` 添加进度追踪
- [ ] 实现有效观看时长计算（去重、排除快进）
- [ ] 实现定时进度上报（30s 间隔）

### 2.2 事件上报
- [ ] `video_start` - 首次播放
- [ ] `video_progress` - 定时进度
- [ ] `video_pause` - 暂停时上报
- [ ] `video_seek` - 跳转记录
- [ ] `video_complete` - 完成标记（95%）
- [ ] `video_exit` - 退出时上报

### 2.3 断点续播
- [ ] 本地缓存最后播放位置
- [ ] 重新进入时恢复播放位置

---

## Phase 3: 直播出勤上报 (P0)

### 3.1 事件上报
- [ ] `live_enter` - 进入直播间
- [ ] `live_leave` - 离开直播间
- [ ] `live_heartbeat` - 心跳（60s）

### 3.2 出勤追踪
- [ ] 记录进入时间
- [ ] 计算停留时长
- [ ] 处理 App 后台/前台切换
- [ ] 处理网络断开重连

---

## Phase 4: 图文资料预览上报 (P1)

### 4.1 事件上报
- [ ] `document_open` - 打开文档
- [ ] `document_page` - PDF 翻页
- [ ] `document_scroll` - 滚动停留（>3s）
- [ ] `document_close` - 关闭文档
- [ ] `document_download` - 下载文件

### 4.2 进度追踪
- [ ] PDF 已浏览页数记录
- [ ] 图片停留时间记录
- [ ] 预览完成状态判定

---

## Phase 5: 用户行为上报 (P0)

### 5.1 页面访问追踪
- [ ] 创建 `AnalyticsRouteObserver` 路由监听器
- [ ] 实现 `page_view` 事件上报
- [ ] 实现 `page_leave` 事件上报
- [ ] 计算页面停留时长
- [ ] 记录页面来源（referrer）
- [ ] 提取路由参数并上报

### 5.2 路由集成
- [ ] 在 `app_router.dart` 中注册 `AnalyticsRouteObserver`
- [ ] 配置页面名称映射规则
- [ ] 处理特殊路由（如带参数的动态路由）
- [ ] 测试路由跳转追踪

### 5.3 Tab 切换追踪
- [ ] 创建 `TabSwitchTracker` 组件
- [ ] 在主导航页面集成 Tab 切换监听
- [ ] 实现 `tab_switch` 事件上报
- [ ] 记录 Tab 切换时间和方向

### 5.4 按钮点击追踪
- [ ] 创建 `TrackableButton` 通用组件
- [ ] 定义关键按钮标识符（buttonId）规范
- [ ] 包装重点按钮：进入直播
- [ ] 包装重点按钮：视频播放
- [ ] 包装重点按钮：作业提交
- [ ] 包装重点按钮：资料下载
- [ ] 包装重点按钮：搜索/筛选/排序
- [ ] 包装工作台功能入口卡片

### 5.5 事件模型扩展
- [ ] 定义 `PageViewEvent` 数据结构
- [ ] 定义 `TabSwitchEvent` 数据结构
- [ ] 定义 `ButtonClickEvent` 数据结构
- [ ] 扩展 `AnalyticsService` 添加新的追踪方法

---

## Phase 6: 学习统计页面 (P1)

### 5.1 页面开发
- [ ] 创建学习统计页面（基于 Figma 1432:9909）
- [ ] 工作台添加入口按钮

### 5.2 图表组件
- [ ] 集成 `fl_chart` 库
- [ ] 环形图：课程完成进度
- [ ] 折线图：学习时长趋势
- [ ] 柱状图：周/月对比
- [ ] 进度条：单课程完成度

### 5.3 数据展示
- [ ] 累计学习时长
- [ ] 课程进度概览
- [ ] 作业完成率
- [ ] 直播出勤率
- [ ] 视频观看进度

---

## Phase 7: 测试

### 6.1 单元测试
- [ ] `AnalyticsService` 队列逻辑测试
- [ ] 有效观看时长计算测试
- [ ] 离线缓存/补报测试

### 6.2 集成测试
- [ ] 视频播放全流程上报测试
- [ ] 直播出勤全流程上报测试
- [ ] 资料预览上报测试
- [ ] 页面访问追踪测试
- [ ] Tab 切换追踪测试
- [ ] 按钮点击追踪测试

### 6.3 手工测试
- [ ] 正常网络上报验证
- [ ] 离线后恢复补报验证
- [ ] App 后台/前台切换验证
- [ ] 多场景并发上报验证
- [ ] 页面跳转链路验证（referrer 正确性）
- [ ] 按钮点击去重验证（防止重复点击）

---

## Dependencies (非我方任务)

| 依赖项 | 负责方 | 状态 |
|--------|--------|------|
| 学习统计 API | 后端 | 待开发 |
| 行为上报接口 | 后端 | 待开发 |
| 进度查询接口 | 后端 | 待开发 |
| 数据统计服务 | 后端 | 待开发 |

---

## 新增文件清单

| 文件 | 说明 |
|------|------|
| `lib/shared/services/analytics_service.dart` | 上报服务 |
| `lib/shared/services/analytics_queue.dart` | 上报队列 |
| `lib/shared/services/analytics_cache.dart` | 离线缓存 |
| `lib/shared/services/analytics_events.dart` | 事件定义 |
| `lib/shared/widgets/analytics/trackable_button.dart` | 可追踪按钮组件 |
| `lib/app/router/analytics_route_observer.dart` | 路由监听器 |
| `lib/features/workspace/presentation/pages/learning_stats_page.dart` | 学习统计页面 |

---

## 相关文档

- 详细上报方案: `docs/knowledge/modules/workbench/learning-analytics.md`
- OpenSpec 规划: `openspec/changes/analytics/proposal.md`

---

## 归档前检查

在执行 `openspec archive analytics` 前，必须：
- [ ] ✅ 所有功能任务已完成
- [ ] ✅ 测试任务已完成
- [ ] ✅ 覆盖率达标
- [ ] ✅ CI 测试通过
