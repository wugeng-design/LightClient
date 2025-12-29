import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/video_player_engine.dart';
import 'video_player_debug_provider.dart';

/// 视频播放器调试页面
///
/// 提供以下调试选项：
/// - 引擎选择（Auto/WebView/MediaKit）
/// - 显示调试信息开关
class VideoPlayerDebugPage extends ConsumerWidget {
  const VideoPlayerDebugPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedEngine = ref.watch(videoPlayerDebugEngineProvider);
    final showDebugInfo = ref.watch(videoPlayerDebugShowInfoProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('视频播放器调试'),
      ),
      body: ListView(
        children: [
          // 引擎选择
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text(
              '播放引擎',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: Colors.grey,
              ),
            ),
          ),
          _buildEngineOption(
            context,
            ref,
            engine: VideoPlayerEngine.auto,
            title: '自动选择',
            subtitle: '根据平台和视频源自动选择最佳引擎',
            selectedEngine: selectedEngine,
          ),
          _buildEngineOption(
            context,
            ref,
            engine: VideoPlayerEngine.webview,
            title: 'WebView',
            subtitle: 'HTML5 播放器，启动快 (~3s)，仅支持在线流',
            selectedEngine: selectedEngine,
          ),
          _buildEngineOption(
            context,
            ref,
            engine: VideoPlayerEngine.mediaKit,
            title: 'MediaKit',
            subtitle: 'libmpv 引擎，启动较慢 (~10s)，支持本地文件',
            selectedEngine: selectedEngine,
          ),

          const Divider(height: 32),

          // 调试信息开关
          SwitchListTile(
            title: const Text('显示调试信息'),
            subtitle: const Text('在视频上方显示引擎类型、加载时间等'),
            value: showDebugInfo,
            onChanged: (value) {
              ref.read(videoPlayerDebugShowInfoProvider.notifier).state = value;
            },
          ),

          const Divider(height: 32),

          // 引擎说明
          const Padding(
            padding: EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '引擎说明',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey,
                  ),
                ),
                SizedBox(height: 12),
                _InfoCard(
                  icon: Icons.web,
                  title: 'WebView 引擎',
                  points: [
                    '使用系统 WebView 播放 HLS 流',
                    'iOS/macOS: 原生 HLS 支持',
                    'Android: hls.js 回退',
                    '优点: 启动快，内存占用低',
                    '缺点: 不支持本地文件',
                  ],
                ),
                SizedBox(height: 12),
                _InfoCard(
                  icon: Icons.movie,
                  title: 'MediaKit 引擎',
                  points: [
                    '基于 libmpv/FFmpeg',
                    '支持几乎所有视频格式',
                    '支持本地文件播放',
                    '优点: 功能完整，格式支持广',
                    '缺点: 启动较慢，包体积大',
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEngineOption(
    BuildContext context,
    WidgetRef ref, {
    required VideoPlayerEngine engine,
    required String title,
    required String subtitle,
    required VideoPlayerEngine selectedEngine,
  }) {
    final isSelected = selectedEngine == engine;

    return RadioListTile<VideoPlayerEngine>(
      title: Text(title),
      subtitle: Text(
        subtitle,
        style: const TextStyle(fontSize: 12),
      ),
      value: engine,
      groupValue: selectedEngine,
      onChanged: (value) {
        if (value != null) {
          ref.read(videoPlayerDebugEngineProvider.notifier).state = value;
        }
      },
      secondary: Icon(
        _getEngineIcon(engine),
        color: isSelected ? Theme.of(context).primaryColor : Colors.grey,
      ),
    );
  }

  IconData _getEngineIcon(VideoPlayerEngine engine) {
    return switch (engine) {
      VideoPlayerEngine.auto => Icons.auto_awesome,
      VideoPlayerEngine.webview => Icons.web,
      VideoPlayerEngine.mediaKit => Icons.movie,
    };
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({
    required this.icon,
    required this.title,
    required this.points,
  });

  final IconData icon;
  final String title;
  final List<String> points;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.grey.shade100,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: Colors.grey.shade700),
              const SizedBox(width: 8),
              Text(
                title,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: Colors.grey.shade800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ...points.map((point) => Padding(
                padding: const EdgeInsets.only(left: 4, top: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('• ', style: TextStyle(color: Colors.grey.shade600)),
                    Expanded(
                      child: Text(
                        point,
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ),
                  ],
                ),
              )),
        ],
      ),
    );
  }
}
