# Capability: video-player

统一视频播放器组件，支持多场景、多平台、多引擎。

## ADDED Requirements

### Requirement: VideoSource 视频源抽象

系统 SHALL 提供统一的视频源抽象，MUST 支持 URL、HLS、Lesson 等多种输入方式。

#### Scenario: 通过 URL 创建视频源
- Given 一个有效的视频 URL
- When 调用 `VideoSource.url(url)`
- Then 返回 UrlVideoSource 实例
- And 可用于任何引擎播放

#### Scenario: 通过 HLS m3u8 创建视频源
- Given 一个有效的 m3u8 URL
- When 调用 `VideoSource.hls(m3u8Url)`
- Then 返回 HlsVideoSource 实例
- And WebView 引擎可快速启动播放

#### Scenario: 从 Lesson 创建视频源
- Given 一个包含 videoFile 的 Lesson 对象
- When 调用 `VideoSource.lesson(lesson)`
- Then 返回 LessonVideoSource 实例
- And Controller 会异步获取视频 URL

#### Scenario: 通过本地文件创建视频源
- Given 一个有效的本地视频文件路径
- When 调用 `VideoSource.file(filePath)`
- Then 返回 FileVideoSource 实例
- And 可用于 Native/MediaKit 引擎离线播放

#### Scenario: 从 IM 视频消息创建视频源
- Given 一个 VideoMessage 对象
- When 调用 `VideoSource.message(message)`
- Then 返回 MessageVideoSource 实例
- And 自动选择在线 URL 或离线文件路径

---

### Requirement: VideoPlayerController 统一控制接口

系统 SHALL 提供与引擎无关的播放控制 API，MUST 包含 play/pause/seek/dispose 等标准方法。

#### Scenario: 初始化播放器
- Given 一个 VideoPlayerController 实例
- When 调用 `initialize(source)` 传入视频源
- Then 播放器进入 loading 状态
- And 加载完成后进入 ready 状态
- And 失败时进入 error 状态

#### Scenario: 播放控制
- Given 播放器处于 ready 或 paused 状态
- When 调用 `play()`
- Then 视频开始播放
- And 状态变为 playing

#### Scenario: 暂停控制
- Given 播放器处于 playing 状态
- When 调用 `pause()`
- Then 视频暂停播放
- And 状态变为 paused

#### Scenario: 进度跳转
- Given 播放器处于 ready/playing/paused 状态
- When 调用 `seek(duration)`
- Then 视频跳转到指定位置
- And position 更新为目标位置

#### Scenario: 状态流订阅
- Given 一个 VideoPlayerController 实例
- When 订阅 `stateStream`
- Then 收到所有状态变化事件
- And 包含 position, duration, isPlaying, isBuffering 等

---

### Requirement: 多引擎支持

系统 SHALL 支持 WebView 和 MediaKit 两种播放引擎，MUST 根据平台和视频源自动选择最佳引擎。

#### Scenario: 在线流使用 WebView 引擎
- Given 运行在 iOS/macOS/Android 平台
- And 播放在线 HLS 流
- When engine 设置为 auto
- Then 自动选择 WebView 引擎
- And 启动时间约 3 秒

#### Scenario: 离线视频使用 MediaKit 引擎
- Given 视频源是本地文件
- When engine 设置为 auto
- Then 自动选择 MediaKit 引擎
- And 使用 libmpv 播放本地文件

#### Scenario: 桌面端使用 MediaKit 引擎
- Given 运行在 Windows 或 Linux 平台
- When engine 设置为 auto
- Then 自动选择 MediaKit 引擎
- And WebView 不可用时作为唯一选择

#### Scenario: 手动指定引擎
- Given 任意平台
- When engine 设置为特定值（webview 或 mediaKit）
- Then 使用指定引擎
- And 平台不支持时 fallback 到另一引擎

---

### Requirement: VideoPlayer Widget

系统 SHALL 提供开箱即用的 VideoPlayer Widget，MUST 支持 autoPlay、initialPosition、onProgress 等配置。

#### Scenario: 基础播放
- Given 一个有效的 VideoSource
- When 渲染 `VideoPlayer(source: source)`
- Then 显示视频播放器
- And 包含默认控制栏
- And 可以播放/暂停/拖动进度

#### Scenario: 自动播放
- Given autoPlay 设置为 true
- When VideoPlayer 初始化完成
- Then 自动开始播放
- And 无需用户交互

#### Scenario: 初始位置
- Given initialPosition 设置为 Duration(minutes: 5)
- When VideoPlayer 初始化完成
- Then 从第 5 分钟开始播放
- And position 显示为 05:00

#### Scenario: 进度回调
- Given onProgress 回调已设置
- When 视频播放位置变化
- Then 触发 onProgress 回调
- And 传入当前 Duration

---

### Requirement: VideoPlayerOverlay 控制栏

系统 SHALL 提供多种控制栏样式，MUST 支持 full/minimal/none/custom 四种模式。

#### Scenario: 完整控制栏
- Given overlay 设置为 `VideoPlayerOverlay.full()`
- When 渲染 VideoPlayer
- Then 显示完整控制栏
- And 包含进度条、播放按钮、时间、全屏按钮

#### Scenario: 简约控制栏
- Given overlay 设置为 `VideoPlayerOverlay.minimal()`
- When 渲染 VideoPlayer
- Then 显示简约控制栏
- And 仅包含播放按钮和细进度条

#### Scenario: 无控制栏
- Given overlay 设置为 `VideoPlayerOverlay.none()`
- When 渲染 VideoPlayer
- Then 不显示控制栏
- And 点击可显示播放按钮

#### Scenario: 自定义控制栏
- Given overlay 设置为 `VideoPlayerOverlay.custom(builder)`
- When 渲染 VideoPlayer
- Then 使用 builder 函数构建控制栏
- And builder 接收 context 和 controller 参数

---

### Requirement: VideoThumbnail 视频缩略图

系统 SHALL 提供视频缩略图组件，MUST 支持首帧图片、播放图标、时长显示。

#### Scenario: 显示视频缩略图
- Given 一个包含 coverUrl 和 duration 的视频信息
- When 渲染 `VideoThumbnail(coverUrl, duration)`
- Then 显示首帧图片
- And 居中显示播放图标
- And 右下角显示时长标签

#### Scenario: 点击进入全屏播放
- Given 已渲染的 VideoThumbnail
- When 用户点击缩略图
- Then 触发 onTap 回调
- And 可导航到全屏播放页面

---

### Requirement: VideoPlayerFullScreen 全屏播放

系统 SHALL 提供全屏视频播放页面，MUST 支持自动播放和手势退出。

#### Scenario: 全屏播放视频
- Given 一个有效的 VideoSource
- When 打开 VideoPlayerFullScreenPage
- Then 全屏显示视频播放器
- And 自动开始播放
- And 使用简约控制栏

#### Scenario: 手势退出全屏
- Given 正在全屏播放视频
- When 用户下滑手势
- Then 退出全屏播放页面
- And 停止视频播放

---

### Requirement: 离线视频播放

系统 SHALL 支持离线视频播放，MUST 自动检测网络状态选择播放源。

#### Scenario: 播放已下载的视频
- Given 视频已下载到本地
- When 使用 `VideoSource.file(localPath)` 播放
- Then 使用 Native 引擎播放本地文件
- And 无需网络连接

#### Scenario: 自动切换在线/离线源
- Given 一个 VideoMessage 同时有在线 URL 和本地文件
- When 网络不可用时播放
- Then 自动使用本地文件播放
- And 网络恢复后仍使用本地文件（优先）
