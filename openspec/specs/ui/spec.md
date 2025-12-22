# UI (User Interface) Capability

> 应用 UI 组件和页面规格

## Overview

AriseEdx 应用 UI 层，包括首页、工作台、个人中心等页面，遵循响应式设计（840dp 断点）。

**技术栈:**
- Flutter Widget
- Riverpod (状态管理)
- GoRouter (路由)
- 响应式: Mobile (<840dp) / Desktop (≥840dp)

---

## Requirements

### Requirement: Navigation Structure

系统 SHALL 提供 4-Tab 导航结构。

#### Scenario: Mobile navigation
- **WHEN** 应用在移动端运行 (<840dp)
- **THEN** 显示底部 Tab 导航
- **AND** 包含: 首页、学习/工作台、消息、我的

#### Scenario: Desktop navigation
- **WHEN** 应用在桌面端运行 (≥840dp)
- **THEN** 显示侧边栏导航

---

### Requirement: Home Page

系统 SHALL 展示用户首页信息。

#### Scenario: Display user greeting
- **WHEN** 用户进入首页
- **THEN** 显示用户头像和问候语
- **AND** 显示课程列表

---

### Requirement: Media Players

系统 SHALL 提供媒体播放组件。

#### Scenario: Video playback
- **WHEN** 用户点击视频资源
- **THEN** 使用视频播放器播放

#### Scenario: Audio playback
- **WHEN** 用户点击音频资源
- **THEN** 使用音频播放器播放

#### Scenario: PDF viewing
- **WHEN** 用户点击 PDF 文件
- **THEN** 使用 PDF 阅读器显示

---

## Current Implementation Status

| 功能 | 状态 | 文件位置 |
|------|------|----------|
| 4-Tab 导航 | ✅ | `navigation_constants.dart` |
| 首页 | ✅ | `home/` |
| 视频播放器 | ✅ | `video_player_widget.dart` |
| 音频播放器 | ✅ | `audio_player_widget.dart` |
| PDF 阅读器 | ✅ | `pdf_viewer_widget.dart` |
| 富文本编辑器 | ✅ | `rich_text_editor_widget.dart` |
| 文件上传 | ✅ | `attachment_upload_widget.dart` |
