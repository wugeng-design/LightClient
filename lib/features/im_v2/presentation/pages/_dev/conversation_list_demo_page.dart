import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../conversation_list_page.dart';

/// ConversationListPage 快速验证入口
///
/// 用于开发时快速启动会话列表页
void main() {
  runApp(
    const ProviderScope(
      child: MaterialApp(
        home: ConversationListPage(),
        debugShowCheckedModeBanner: false,
      ),
    ),
  );
}
