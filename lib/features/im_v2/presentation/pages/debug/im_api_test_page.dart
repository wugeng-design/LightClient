/// IM API 测试页面
///
/// 用于测试 IM 相关的 API 接口，支持：
/// - 获取会话列表并选择会话
/// - 对选中会话执行各种 API 操作
/// - 获取群成员列表并对成员执行操作
/// - 保存请求历史记录
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_test_conversation_panel.dart';
import 'api_test_history_panel.dart';
import 'api_test_member_panel.dart';
import 'api_test_models.dart';
import 'api_test_operation_panel.dart';
import 'api_test_result_panel.dart';
import 'api_test_service.dart';

/// IM API 测试页面
class ImApiTestPage extends ConsumerStatefulWidget {
  const ImApiTestPage({super.key});

  @override
  ConsumerState<ImApiTestPage> createState() => _ImApiTestPageState();
}

class _ImApiTestPageState extends ConsumerState<ImApiTestPage> {
  // 状态
  List<ApiConversationDto> _conversations = [];
  List<ApiMemberDto> _members = [];
  ApiConversationDto? _selectedConversation;
  ApiMemberDto? _selectedMember;
  ApiTestResult? _result;

  bool _isLoadingConversations = false;
  bool _isLoadingMembers = false;
  bool _isExecuting = false;

  int _memberTotal = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('IM API 测试'),
        actions: [
          // 历史记录按钮
          IconButton(
            icon: const Icon(Icons.history),
            onPressed: _showHistory,
            tooltip: '请求历史',
          ),
          // 刷新按钮
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _fetchConversations,
            tooltip: '刷新会话',
          ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    return Column(
      children: [
        // 顶部：获取会话按钮
        _buildFetchConversationsBar(),
        const Divider(height: 1),
        // 主体区域
        Expanded(
          child: Row(
            children: [
              // 左侧：会话列表
              SizedBox(
                width: 200,
                child: ApiTestConversationPanel(
                  conversations: _conversations,
                  selectedId: _selectedConversation?.id,
                  onSelect: _onSelectConversation,
                  isLoading: _isLoadingConversations,
                ),
              ),
              const VerticalDivider(width: 1),
              // 右侧：操作面板 + 成员列表 + 结果
              Expanded(
                child: Column(
                  children: [
                    // 操作面板
                    Expanded(
                      flex: 2,
                      child: ApiTestOperationPanel(
                        selectedConversation: _selectedConversation,
                        selectedMember: _selectedMember,
                        onExecute: _executeOperation,
                        isExecuting: _isExecuting,
                      ),
                    ),
                    // 成员列表（获取成员后显示）
                    if (_members.isNotEmpty || _isLoadingMembers)
                      ApiTestMemberPanel(
                        members: _members,
                        selectedUserId: _selectedMember?.userId,
                        onSelect: _onSelectMember,
                        isLoading: _isLoadingMembers,
                        total: _memberTotal,
                      ),
                    const Divider(height: 1),
                    // 结果面板
                    Expanded(
                      flex: 3,
                      child: ApiTestResultPanel(
                        result: _result,
                        onClear: () => setState(() => _result = null),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildFetchConversationsBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      color: Colors.grey[50],
      child: Row(
        children: [
          ElevatedButton.icon(
            onPressed: _isLoadingConversations ? null : _fetchConversations,
            icon: _isLoadingConversations
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.download, size: 18),
            label: const Text('获取会话列表'),
          ),
          const SizedBox(width: 12),
          if (_conversations.isNotEmpty) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.green.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(Icons.check_circle, size: 14, color: Colors.green),
                  const SizedBox(width: 4),
                  Text(
                    '${_conversations.length} 个会话',
                    style: const TextStyle(fontSize: 12, color: Colors.green),
                  ),
                ],
              ),
            ),
          ],
          const Spacer(),
          // 清空状态
          if (_selectedConversation != null || _members.isNotEmpty)
            TextButton.icon(
              onPressed: _clearState,
              icon: const Icon(Icons.clear_all, size: 16),
              label: const Text('清空状态'),
            ),
        ],
      ),
    );
  }

  void _onSelectConversation(ApiConversationDto conversation) {
    setState(() {
      _selectedConversation = conversation;
      _selectedMember = null;
      _members = [];
      _memberTotal = 0;
    });
  }

  void _onSelectMember(ApiMemberDto? member) {
    setState(() {
      _selectedMember = member;
    });
  }

  void _clearState() {
    setState(() {
      _selectedConversation = null;
      _selectedMember = null;
      _members = [];
      _memberTotal = 0;
      _result = null;
    });
  }

  Future<void> _fetchConversations() async {
    setState(() {
      _isLoadingConversations = true;
    });

    try {
      final service = ref.read(apiTestServiceProvider);
      final result = await service.execute(
        operation: ApiOperation.getConversations,
      );

      setState(() {
        _result = result;
        _isLoadingConversations = false;
      });

      // 记录历史
      _addHistory(
        ApiOperation.getConversations,
        '/conversations',
        null,
        result,
      );

      if (result.success && result.response != null) {
        final conversations =
            ApiTestService.parseConversationsResponse(result.response!);
        setState(() {
          _conversations = conversations;
        });
      }
    } catch (e) {
      setState(() {
        _isLoadingConversations = false;
        _result = ApiTestResult.failure(errorMessage: e.toString());
      });
    }
  }

  Future<void> _executeOperation(
    ApiOperation operation,
    Map<String, dynamic> params,
  ) async {
    setState(() {
      _isExecuting = true;
    });

    try {
      final service = ref.read(apiTestServiceProvider);

      // 特殊处理：获取成员
      if (operation == ApiOperation.getMembers) {
        await _fetchMembers(params);
        return;
      }

      final result = await service.execute(
        operation: operation,
        params: params,
        conversationId: _selectedConversation?.id,
        userId: _selectedMember?.userId,
      );

      setState(() {
        _result = result;
        _isExecuting = false;
      });

      // 记录历史
      final endpoint = _buildEndpoint(operation, params);
      _addHistory(operation, endpoint, params, result);

      // 如果是影响会话的操作，可能需要刷新会话列表
      if (result.success &&
          (operation == ApiOperation.updateConversation ||
              operation == ApiOperation.muteAll ||
              operation == ApiOperation.disbandGroup ||
              operation == ApiOperation.quitGroup)) {
        // 可选：自动刷新会话列表
      }
    } catch (e) {
      setState(() {
        _isExecuting = false;
        _result = ApiTestResult.failure(errorMessage: e.toString());
      });
    }
  }

  Future<void> _fetchMembers(Map<String, dynamic> params) async {
    if (_selectedConversation == null) return;

    setState(() {
      _isLoadingMembers = true;
    });

    try {
      final service = ref.read(apiTestServiceProvider);
      final result = await service.execute(
        operation: ApiOperation.getMembers,
        params: params,
        conversationId: _selectedConversation!.id,
      );

      setState(() {
        _result = result;
        _isLoadingMembers = false;
        _isExecuting = false;
      });

      // 记录历史
      final endpoint =
          '/conversations/${_selectedConversation!.id}/members';
      _addHistory(ApiOperation.getMembers, endpoint, params, result);

      if (result.success && result.response != null) {
        final members =
            ApiTestService.parseMembersResponse(result.response!);
        setState(() {
          _members = members;
          // 解析 total
          try {
            final data = result.response!;
            final match = RegExp(r'"total"\s*:\s*(\d+)').firstMatch(data);
            if (match != null) {
              _memberTotal = int.parse(match.group(1)!);
            }
          } catch (_) {}
        });
      }
    } catch (e) {
      setState(() {
        _isLoadingMembers = false;
        _isExecuting = false;
        _result = ApiTestResult.failure(errorMessage: e.toString());
      });
    }
  }

  String _buildEndpoint(ApiOperation operation, Map<String, dynamic>? params) {
    var endpoint = operation.endpoint;

    if (_selectedConversation != null) {
      endpoint =
          endpoint.replaceAll(':id', _selectedConversation!.id.toString());
    }
    if (_selectedMember != null) {
      endpoint =
          endpoint.replaceAll(':userId', _selectedMember!.userId.toString());
    }
    if (params?['jid'] != null) {
      endpoint = endpoint.replaceAll(':jid', params!['jid'].toString());
    }

    return endpoint;
  }

  void _addHistory(
    ApiOperation operation,
    String endpoint,
    Map<String, dynamic>? params,
    ApiTestResult result,
  ) {
    final history = ApiRequestHistory(
      id: ApiRequestHistory.generateId(),
      timestamp: DateTime.now(),
      operation: operation,
      endpoint: endpoint,
      params: params,
      statusCode: result.statusCode,
      response: result.response,
      duration: result.duration,
      success: result.success,
      errorMessage: result.errorMessage,
    );

    ref.read(apiTestHistoryProvider.notifier).add(history);
  }

  void _showHistory() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return Consumer(
          builder: (context, ref, _) {
            final history = ref.watch(apiTestHistoryProvider);
            return ApiTestHistoryPanel(
              history: history,
              onReplay: (h) {
                Navigator.pop(context);
                _replayRequest(h);
              },
              onClear: () {
                ref.read(apiTestHistoryProvider.notifier).clear();
              },
              onViewDetail: (h) {
                Navigator.pop(context);
                _showHistoryDetail(h);
              },
            );
          },
        );
      },
    );
  }

  void _replayRequest(ApiRequestHistory history) {
    _executeOperation(history.operation, history.params ?? {});
  }

  void _showHistoryDetail(ApiRequestHistory history) {
    showDialog(
      context: context,
      builder: (context) => ApiTestHistoryDetailDialog(history: history),
    );
  }
}
