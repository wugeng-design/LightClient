# Proposal: 语音消息功能

> **优先级**: P2 (2期功能)
> **预估工时**: 1-1.5 天
> **创建时间**: 2025-12-04

---

## 1. Why - 为什么做

### 背景
- 当前 IM 模块支持文本、图片、视频、文件消息
- 语音消息是 IM 核心功能之一，用户期望值高
- 系统已有 `MessageContentType.audio` 枚举和 `AudioMessage` mapper，但缺少发送能力

### 用户价值
- 打字不便时快速发送消息
- 表达情感更丰富
- 与主流 IM 应用功能对齐

---

## 2. What - 做什么

### 功能范围

| 功能 | 包含 | 说明 |
|------|------|------|
| 语音录制 | ✅ | 长按录音，松开发送 |
| 背景降噪 | ✅ | 使用 record 包内置降噪 |
| 上滑取消 | ✅ | 取消录音，删除临时文件 |
| 波形显示 | ✅ | 录制时实时振幅波形 |
| 语音播放 | ✅ | 复用 flutter_chat_ui AudioMessage |
| 语音转文字 | ❌ | 不在本期范围 |

### 技术方案

#### 录制库选择：record (v6.1.2)

**选择理由**:
- 全平台支持（iOS/Android/Web/Desktop）
- 内置降噪（Android/iOS/Windows/macOS）
- 实时振幅获取（波形显示）
- 维护活跃

**备选**: flutter_sound (无内置降噪，体积大)

#### 降噪方案：record 内置系统级降噪

| 方案 | 难度 | 效果 | 选择 |
|------|------|------|------|
| record 内置降噪 | 简单 | ⭐⭐⭐ | ✅ 选用 |
| AI 模型降噪 | 复杂 | ⭐⭐⭐⭐⭐ | ❌ 包体积大 |
| 云端降噪 | 中等 | ⭐⭐⭐⭐⭐ | ❌ 增加延迟和成本 |

#### 音频格式

```
格式: AAC (兼容性好) 或 Opus (体积小)
采样率: 16000 Hz (语音足够)
最大时长: 60 秒
```

---

## 3. How - 怎么做

### 架构设计

```
┌─────────────────────────────────────────────────────────┐
│                      UI 层                              │
├─────────────────────────────────────────────────────────┤
│  VoiceRecordButton                                      │
│  ├─ 长按开始录音                                         │
│  ├─ 松开发送 / 上滑取消                                  │
│  ├─ 实时波形显示（振幅数据）                              │
│  └─ 录音时长显示                                         │
└───────────────────────┬─────────────────────────────────┘
                        │
┌───────────────────────▼─────────────────────────────────┐
│                   Data 层                               │
├─────────────────────────────────────────────────────────┤
│  AudioRecorderService (新增)                            │
│  ├─ startRecording()     // 开始录音，启用降噪          │
│  ├─ stopRecording()      // 停止，返回文件路径+时长      │
│  ├─ cancelRecording()    // 取消，删除临时文件           │
│  └─ amplitudeStream      // 振幅流，驱动波形             │
├─────────────────────────────────────────────────────────┤
│  MediaMessageSender.sendAudioOptimistic() (新增)        │
│  ├─ 复用现有上传流程                                     │
│  ├─ 设置 contentType = audio                            │
│  └─ media.mediaDuration = 录音时长                      │
└─────────────────────────────────────────────────────────┘
```

### 复用现有组件

| 组件 | 状态 | 说明 |
|------|------|------|
| `MessageContentType.audio` | ✅ 已有 | 无需修改 |
| `MessageMediaInfo.mediaDuration` | ✅ 已有 | 存储时长 |
| `MessageMediaInfo.audioWaveform` | ✅ 已有 | 存储波形数据 |
| `MessageMapper` audio case | ✅ 已有 | 转换为 AudioMessage |
| `MediaUploadQueue` | ✅ 复用 | 上传队列 |
| `flutter_chat_ui AudioMessage` | ✅ 已有 | 播放 UI |

### 新增组件

| 组件 | 位置 | 职责 |
|------|------|------|
| `AudioRecorderService` | `data/services/` | 录音服务封装 |
| `VoiceRecordButton` | `presentation/widgets/input/` | 录音按钮 UI |
| `MediaMessageSender.sendAudioOptimistic()` | `data/coordinators/senders/` | 发送方法 |
| `audioRecorderServiceProvider` | `presentation/providers/` | Provider |

---

## 4. Impact - 影响范围

### 文件变更

| 类型 | 文件 | 变更 |
|------|------|------|
| 新增 | `data/services/audio_recorder_service.dart` | 录音服务 |
| 新增 | `presentation/widgets/input/voice_record_button.dart` | 录音按钮 |
| 修改 | `data/coordinators/senders/media_message_sender.dart` | 添加 sendAudioOptimistic |
| 修改 | `presentation/providers/upload_providers.dart` | 添加 Provider |
| 修改 | `presentation/widgets/input/chat_input_area.dart` | 集成录音按钮 |
| 修改 | `pubspec.yaml` | 添加 record 依赖 |
| 修改 | `ios/Runner/Info.plist` | 麦克风权限 |
| 修改 | `android/app/src/main/AndroidManifest.xml` | 麦克风权限 |

### 依赖变更

```yaml
dependencies:
  record: ^6.1.2  # 新增
```

### 权限变更

**iOS** (Info.plist):
```xml
<key>NSMicrophoneUsageDescription</key>
<string>需要麦克风权限以发送语音消息</string>
```

**Android** (AndroidManifest.xml):
```xml
<uses-permission android:name="android.permission.RECORD_AUDIO"/>
```

---

## 5. Risks - 风险

| 风险 | 概率 | 影响 | 缓解措施 |
|------|------|------|---------|
| Web 平台降噪效果差 | 中 | 低 | 可接受，Web 用户少 |
| 权限被拒绝 | 低 | 中 | 友好提示引导开启 |
| 录音文件过大 | 低 | 低 | 限制最大时长 60s |

---

## 6. References

- [record | pub.dev](https://pub.dev/packages/record)
- [flutter_sound | pub.dev](https://pub.dev/packages/flutter_sound)
- [100ms Noise Cancellation](https://www.100ms.live/docs/flutter/v2/how-to-guides/extend-capabilities/noise-cancellation)
