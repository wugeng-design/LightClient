/// 语音消息渲染组件
///
/// Phase 19: 媒体消息支持
///
/// 功能：
/// - 语音条 UI
/// - 播放/暂停按钮
/// - 时长显示
/// - 原地播放（不跳转页面）
import 'package:flutter/material.dart';
import 'package:flutter_chat_core/flutter_chat_core.dart' as chat_core;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/media/audio_playback_provider.dart';
import '../../theme/im_design_tokens.dart';
import '../../theme/message_styles.dart';

/// 语音消息 Widget
///
/// 用于替代 flutter_chat_ui 的默认 AudioMessage 渲染
///
/// 功能:
/// - 语音条 UI
/// - 播放/暂停控制
/// - 时长/进度显示
/// - 原地播放，全局只播放一个
class ImAudioMessageWidget extends ConsumerWidget {
  const ImAudioMessageWidget({
    super.key,
    required this.message,
    required this.isSentByMe,
  });

  final chat_core.AudioMessage message;
  final bool isSentByMe;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = ImDesignTokens.colorSchemeOf(context);
    final playbackState = ref.watch(audioPlaybackProvider);

    // 检查当前消息是否正在播放
    final isThisPlaying = isMessagePlaying(playbackState, message.id);
    final isThisActive = playbackState.currentMessageId == message.id;

    // 显示的时长文本
    final displayDuration = isThisActive
        ? _formatDuration(playbackState.duration - playbackState.position)
        : _formatDuration(message.duration);

    return GestureDetector(
      onTap: () => _onTap(ref),
      child: Container(
        constraints: const BoxConstraints(minWidth: 120, maxWidth: 200),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: isSentByMe
              ? colors.messageBubbleSent
              : colors.messageBubbleReceived,
          borderRadius: isSentByMe
              ? MessageStyles.bubbleRadiusSent
              : MessageStyles.bubbleRadiusReceived,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // 声波图标（发送的在右边，接收的在左边）
            if (!isSentByMe) ...[
              _buildSoundWaveIcon(colors, isThisPlaying),
              const SizedBox(width: 8),
            ],
            // 时长显示
            Text(
              displayDuration,
              style: TextStyle(
                fontSize: 14,
                color: colors.textPrimary,
              ),
            ),
            // 声波图标（发送的在右边）
            if (isSentByMe) ...[
              const SizedBox(width: 8),
              Transform.flip(
                flipX: true,
                child: _buildSoundWaveIcon(colors, isThisPlaying),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// 声波图标（类似微信的圆弧声波）
  Widget _buildSoundWaveIcon(ImColorScheme colors, bool isPlaying) {
    return SizedBox(
      width: 20,
      height: 20,
      child: isPlaying
          ? _AnimatedSoundWave(color: colors.primary)
          : _StaticSoundWave(color: colors.textSecondary),
    );
  }

  void _onTap(WidgetRef ref) {
    ref.read(audioPlaybackProvider.notifier).togglePlay(
          message.id,
          message.source,
        );
  }

  String _formatDuration(Duration duration) {
    if (duration.isNegative) return '0:00';
    final minutes = duration.inMinutes;
    final seconds = duration.inSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }
}

/// 静态声波图标（3个圆弧）
class _StaticSoundWave extends StatelessWidget {
  const _StaticSoundWave({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: const Size(20, 20),
      painter: _SoundWavePainter(color: color, opacity: 1.0),
    );
  }
}

/// 动画声波图标（圆弧逐个闪烁）
class _AnimatedSoundWave extends StatefulWidget {
  const _AnimatedSoundWave({required this.color});

  final Color color;

  @override
  State<_AnimatedSoundWave> createState() => _AnimatedSoundWaveState();
}

class _AnimatedSoundWaveState extends State<_AnimatedSoundWave>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 1000),
      vsync: this,
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return CustomPaint(
          size: const Size(20, 20),
          painter: _AnimatedSoundWavePainter(
            color: widget.color,
            progress: _controller.value,
          ),
        );
      },
    );
  }
}

/// 声波绘制器（静态）
class _SoundWavePainter extends CustomPainter {
  _SoundWavePainter({required this.color, required this.opacity});

  final Color color;
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha: opacity)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;

    final center = Offset(size.width * 0.3, size.height / 2);

    // 绘制3个圆弧
    for (int i = 0; i < 3; i++) {
      final radius = 4.0 + i * 5.0;
      final rect = Rect.fromCircle(center: center, radius: radius);
      canvas.drawArc(rect, -0.8, 1.6, false, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SoundWavePainter oldDelegate) {
    return oldDelegate.opacity != opacity || oldDelegate.color != color;
  }
}

/// 声波绘制器（动画 - 逐个显示）
class _AnimatedSoundWavePainter extends CustomPainter {
  _AnimatedSoundWavePainter({required this.color, required this.progress});

  final Color color;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * 0.3, size.height / 2);

    // 绘制3个圆弧，根据进度逐个显示
    for (int i = 0; i < 3; i++) {
      // 计算每个弧的显示时间段
      final arcStart = i / 3.0;
      final arcEnd = (i + 1) / 3.0;

      double opacity;
      if (progress >= arcStart && progress < arcEnd) {
        // 当前弧正在显示
        opacity = 1.0;
      } else if (progress >= arcEnd) {
        // 已经过了这个弧
        opacity = 0.3;
      } else {
        // 还没到这个弧
        opacity = 0.3;
      }

      final paint = Paint()
        ..color = color.withValues(alpha: opacity)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round;

      final radius = 4.0 + i * 5.0;
      final rect = Rect.fromCircle(center: center, radius: radius);
      canvas.drawArc(rect, -0.8, 1.6, false, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _AnimatedSoundWavePainter oldDelegate) {
    return oldDelegate.progress != progress || oldDelegate.color != color;
  }
}
