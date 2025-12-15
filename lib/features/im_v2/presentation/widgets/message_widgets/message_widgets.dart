/// 消息渲染组件模块
///
/// Phase 12+: 自定义消息渲染
///
/// 使用默认渲染 (flutter_chat_ui 足够好):
/// - TextMessage: 默认支持链接预览、大 Emoji
/// - ImageMessage: 默认支持缩放预览、加载占位
/// - SystemMessage: 默认居中样式
///
/// 自定义渲染 (需要更好的体验):
/// - AudioMessage → ImAudioMessageWidget (波形、播放控制)
/// - VideoMessage → ImVideoMessageWidget (封面、全屏播放)
/// - FileMessage → ImFileMessageWidget (文件图标、下载进度)
export 'im_audio_message_widget.dart';
export 'im_video_message_widget.dart';
export 'im_file_message_widget.dart';
