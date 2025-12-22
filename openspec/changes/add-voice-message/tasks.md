# Tasks: 语音消息功能

> **状态**: 待开始
> **预估**: 8 小时

---

## Phase 1: 基础设施 (2h)

- [ ] 1.1 添加 `record` 依赖到 pubspec.yaml
- [ ] 1.2 配置 iOS 麦克风权限 (Info.plist)
- [ ] 1.3 配置 Android 麦克风权限 (AndroidManifest.xml)
- [ ] 1.4 实现 `AudioRecorderService`
  - [ ] startRecording() - 开始录音，启用降噪
  - [ ] stopRecording() - 停止，返回文件路径+时长
  - [ ] cancelRecording() - 取消，删除临时文件
  - [ ] amplitudeStream - 振幅流

## Phase 2: 发送逻辑 (1h)

- [ ] 2.1 添加 `MediaMessageSender.sendAudioOptimistic()`
  - [ ] 设置 contentType = audio
  - [ ] 设置 media.mediaDuration
  - [ ] 复用现有上传流程
- [ ] 2.2 添加 `audioRecorderServiceProvider`

## Phase 3: UI 实现 (3h)

- [ ] 3.1 实现 `VoiceRecordButton` 组件
  - [ ] 长按开始录音
  - [ ] 松开发送
  - [ ] 上滑取消
  - [ ] 实时波形显示
  - [ ] 录音时长显示
- [ ] 3.2 集成到 `ChatInputArea`
  - [ ] 切换文本/语音输入模式
  - [ ] 或直接作为附加按钮

## Phase 4: 验证 (2h)

- [ ] 4.1 验证录音+上传流程
- [ ] 4.2 验证播放（flutter_chat_ui AudioMessage）
- [ ] 4.3 测试降噪效果
- [ ] 4.4 测试取消逻辑
- [ ] 4.5 测试权限拒绝场景

---

## 验收标准

- [ ] 长按录音，松开自动发送
- [ ] 上滑取消录音，不发送
- [ ] 录音有降噪效果（对比无降噪）
- [ ] 对方能正常播放语音消息
- [ ] 录音最大 60 秒自动停止
- [ ] 权限拒绝时有友好提示
