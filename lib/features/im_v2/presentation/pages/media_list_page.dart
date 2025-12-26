/// 媒体文件列表页 - Phase 20
///
/// 显示会话中的所有媒体文件（图片、文件、视频、音频）
///
/// 功能:
/// - 分类展示媒体文件
/// - 点击查看大图/打开文件
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_localizations.dart';
import '../../../../core/utils/error_utils.dart';
import '../../../../shared/widgets/overlay/overlay.dart';
import '../../data/mappers/message_mapper.dart';
import '../../domain/entities/im_message.dart';
import '../providers/messages_provider.dart';
import '../theme/im_design_tokens.dart';
import '../widgets/business/media/media_widgets.dart';

/// 媒体消息 Provider
final mediaMessagesProvider =
    StreamProvider.family<List<ImMessage>, String>((ref, conversationBareJid) {
  final dao = ref.watch(messagesDaoProvider);
  return dao.watchMediaMessages(conversationBareJid).map(
    (messages) => messages.map((m) => MessageMapper.toDomain(m)).toList(),
  );
});

/// 媒体文件列表页
class MediaListPage extends ConsumerWidget {
  const MediaListPage({
    super.key,
    required this.conversationBareJid,
    required this.conversationName,
  });

  final String conversationBareJid;
  final String conversationName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = ImDesignTokens.colorSchemeOf(context);
    final l10n = AppLocalizations.of(context);
    final mediaAsync = ref.watch(mediaMessagesProvider(conversationBareJid));

    return DefaultTabController(
      length: 4,
      child: Scaffold(
        backgroundColor: colors.background,
        appBar: _buildAppBar(colors, l10n),
        body: mediaAsync.when(
          data: (messages) => _buildTabContent(messages, colors, l10n),
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => _buildErrorView(e, colors, l10n),
        ),
      ),
    );
  }

  AppBar _buildAppBar(ImColorScheme colors, AppLocalizations l10n) {
    return AppBar(
      backgroundColor: colors.surface,
      elevation: 0,
      leading: Builder(
        builder: (context) => IconButton(
          icon: Icon(Icons.arrow_back_ios, color: colors.textPrimary),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      title: Text(
        l10n.mediaFiles,
        style: TextStyle(
          color: colors.textPrimary,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
      ),
      centerTitle: true,
      bottom: TabBar(
        labelColor: colors.primary,
        unselectedLabelColor: colors.textSecondary,
        indicatorColor: colors.primary,
        tabs: [
          Tab(text: l10n.allMedia),
          Tab(text: l10n.images),
          Tab(text: l10n.files),
          Tab(text: l10n.audioVideo),
        ],
      ),
    );
  }

  Widget _buildTabContent(
    List<ImMessage> messages,
    ImColorScheme colors,
    AppLocalizations l10n,
  ) {
    if (messages.isEmpty) {
      return _buildEmptyState(colors, l10n);
    }
    return TabBarView(
      children: [
        _buildMediaGrid(messages, colors, l10n, null),
        _buildMediaGrid(messages, colors, l10n, MessageContentType.image),
        _buildFileList(messages, colors, l10n),
        _buildMediaGrid(messages, colors, l10n, _audioVideoFilter),
      ],
    );
  }

  Widget _buildEmptyState(ImColorScheme colors, AppLocalizations l10n) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.photo_library_outlined, size: 64, color: colors.textTertiary),
          const SizedBox(height: 16),
          Text(l10n.noMediaFiles, style: TextStyle(fontSize: 16, color: colors.textSecondary)),
        ],
      ),
    );
  }

  Widget _buildMediaGrid(
    List<ImMessage> messages,
    ImColorScheme colors,
    AppLocalizations l10n,
    Object? filter,
  ) {
    final filtered = _filterMessages(messages, filter);
    if (filtered.isEmpty) return _buildEmptyState(colors, l10n);

    return GridView.builder(
      padding: const EdgeInsets.all(4),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 4,
        mainAxisSpacing: 4,
      ),
      itemCount: filtered.length,
      itemBuilder: (context, index) {
        final message = filtered[index];
        return MediaThumbnail(
          message: message,
          colors: colors,
          onTap: () => _onMediaTap(context, message),
        );
      },
    );
  }

  Widget _buildFileList(
    List<ImMessage> messages,
    ImColorScheme colors,
    AppLocalizations l10n,
  ) {
    final files = messages.where((m) => m.contentType == MessageContentType.file).toList();
    if (files.isEmpty) return _buildEmptyState(colors, l10n);

    return ListView.builder(
      itemCount: files.length,
      itemBuilder: (context, index) {
        final message = files[index];
        return MediaFileTile(
          message: message,
          colors: colors,
          onTap: () => _onFileTap(context, message),
        );
      },
    );
  }

  static const _audioVideoFilter = 'audio_video';

  List<ImMessage> _filterMessages(List<ImMessage> messages, Object? filter) {
    if (filter == null) return messages;
    if (filter == MessageContentType.image) {
      return messages.where((m) => m.contentType == MessageContentType.image).toList();
    } else if (filter == _audioVideoFilter) {
      return messages.where((m) =>
        m.contentType == MessageContentType.audio ||
        m.contentType == MessageContentType.video
      ).toList();
    }
    return messages;
  }

  void _onMediaTap(BuildContext context, ImMessage message) {
    // TODO: 实现图片预览
    AppToast.info(context, '查看: ${message.media?.fileUrl ?? message.body}');
  }

  void _onFileTap(BuildContext context, ImMessage message) {
    // TODO: 实现文件下载/打开
    AppToast.info(context, '打开: ${message.media?.fileName ?? "文件"}');
  }

  Widget _buildErrorView(
    Object error,
    ImColorScheme colors,
    AppLocalizations l10n,
  ) {
    final message = ErrorUtils.extractMessage(error, fallback: l10n.networkError);

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.error_outline, size: 64, color: colors.error),
          const SizedBox(height: 16),
          Text(
            l10n.loadFailed,
            style: TextStyle(fontSize: 18, color: colors.textPrimary),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Text(
              message,
              style: TextStyle(fontSize: 14, color: colors.textSecondary),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 16),
          Consumer(
            builder: (context, ref, _) => TextButton.icon(
              onPressed: () =>
                  ref.invalidate(mediaMessagesProvider(conversationBareJid)),
              icon: Icon(Icons.refresh, color: colors.primary),
              label: Text(l10n.retry, style: TextStyle(color: colors.primary)),
            ),
          ),
        ],
      ),
    );
  }
}
