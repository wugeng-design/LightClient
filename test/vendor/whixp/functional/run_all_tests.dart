#!/usr/bin/env dart
/// 功能测试套件运行器
///
/// 按顺序执行所有测试，汇总结果
/// 支持基于 git commit 的结果缓存，跳过已通过的测试
///
/// 用法:
///   dart test/vendor/whixp/functional/run_all_tests.dart
///   dart test/vendor/whixp/functional/run_all_tests.dart --category chat
///   dart test/vendor/whixp/functional/run_all_tests.dart --quick
///   dart test/vendor/whixp/functional/run_all_tests.dart --skip-passed
///   dart test/vendor/whixp/functional/run_all_tests.dart --clear-cache

import 'dart:convert';
import 'dart:io';

// ANSI 颜色
const _reset = '\x1B[0m';
const _bold = '\x1B[1m';
const _red = '\x1B[31m';
const _green = '\x1B[32m';
const _yellow = '\x1B[33m';
const _cyan = '\x1B[36m';
const _gray = '\x1B[90m';

/// 缓存文件路径
const _cacheFile = 'test/vendor/whixp/functional/.test_cache.json';

/// 测试定义
class TestCase {
  final String category;
  final String name;
  final String path;
  final bool isQuick; // 快速测试（基础功能）

  const TestCase(this.category, this.name, this.path, {this.isQuick = false});
}

/// 测试结果
class TestResult {
  final TestCase testCase;
  final bool passed;
  final int exitCode;
  final Duration duration;
  final String? error;
  final bool skipped; // 是否跳过（已缓存通过）

  TestResult({
    required this.testCase,
    required this.passed,
    required this.exitCode,
    required this.duration,
    this.error,
    this.skipped = false,
  });
}

/// 测试缓存管理
class TestCache {
  final Map<String, dynamic> _data;

  TestCache(this._data);

  /// 从文件加载缓存
  static TestCache load() {
    final file = File(_cacheFile);
    if (file.existsSync()) {
      try {
        final content = file.readAsStringSync();
        final data = jsonDecode(content) as Map<String, dynamic>;
        return TestCache(data);
      } catch (_) {
        return TestCache({});
      }
    }
    return TestCache({});
  }

  /// 获取当前 git commit hash
  static Future<String> getCurrentCommit() async {
    try {
      final result = await Process.run('git', ['rev-parse', 'HEAD']);
      if (result.exitCode == 0) {
        return result.stdout.toString().trim().substring(0, 8);
      }
    } catch (_) {}
    return 'unknown';
  }

  /// 检查测试是否已通过（在当前 commit）
  bool isPassed(String testPath, String commit) {
    final key = _makeKey(testPath, commit);
    return _data[key] == true;
  }

  /// 标记测试通过
  void markPassed(String testPath, String commit) {
    final key = _makeKey(testPath, commit);
    _data[key] = true;
  }

  /// 标记测试失败（移除缓存）
  void markFailed(String testPath, String commit) {
    final key = _makeKey(testPath, commit);
    _data.remove(key);
  }

  /// 保存缓存到文件
  void save() {
    final file = File(_cacheFile);
    file.writeAsStringSync(jsonEncode(_data));
  }

  /// 清空缓存
  static void clear() {
    final file = File(_cacheFile);
    if (file.existsSync()) {
      file.deleteSync();
    }
  }

  /// 获取缓存统计
  int get passedCount => _data.values.where((v) => v == true).length;

  String _makeKey(String path, String commit) => '$commit:$path';
}

/// 测试用例列表（按执行顺序）
const allTests = [
  // 1. 连接测试（基础）
  TestCase('connection', '连接服务器', 'connection/test_connect.dart', isQuick: true),
  TestCase('connection', '断开连接', 'connection/test_disconnect.dart', isQuick: true),

  // 2. 服务发现
  TestCase('discovery', '查询服务器功能', 'discovery/test_disco_info.dart', isQuick: true),
  TestCase('discovery', '查询子服务', 'discovery/test_disco_items.dart', isQuick: true),

  // 3. 在线状态
  TestCase('presence', '发送在线状态', 'presence/test_send.dart', isQuick: true),
  TestCase('presence', '接收在线状态', 'presence/test_receive.dart'),

  // 4. 联系人管理
  TestCase('roster', '获取联系人列表', 'roster/test_get.dart', isQuick: true),
  TestCase('roster', '添加联系人', 'roster/test_add.dart'),
  TestCase('roster', '删除联系人', 'roster/test_remove.dart'),

  // 5. 单聊消息
  TestCase('chat', '发送文本消息', 'chat/test_send_text.dart', isQuick: true),
  TestCase('chat', '接收文本消息', 'chat/test_receive_text.dart'),
  TestCase('chat', '消息ID验证', 'chat/test_message_id.dart'),
  TestCase('chat', 'Emoji和特殊字符', 'chat/test_emoji.dart'),
  TestCase('chat', '大消息(10KB)', 'chat/test_large_message.dart'),
  TestCase('chat', '图片消息', 'chat/test_image.dart'),
  TestCase('chat', '消息编辑/撤回', 'chat/test_correction.dart'),
  TestCase('chat', '已读回执', 'chat/test_markers.dart'),
  TestCase('chat', '消息引用', 'chat/test_replies.dart'),

  // 6. 群聊
  TestCase('groupchat', '加入房间', 'groupchat/room/test_join.dart'),
  TestCase('groupchat', '离开房间', 'groupchat/room/test_leave.dart'),
  TestCase('groupchat', '发送群消息', 'groupchat/message/test_send_text.dart'),
  TestCase('groupchat', '接收群消息', 'groupchat/message/test_receive_text.dart'),
  TestCase('groupchat', '群图片消息', 'groupchat/message/test_image.dart'),

  // 7. 文件上传
  TestCase('upload', '请求上传槽位', 'upload/test_request_slot.dart'),
];

Future<void> main(List<String> args) async {
  final category = _getArg(args, '--category');
  final quickOnly = args.contains('--quick');
  final stopOnFail = args.contains('--stop-on-fail');
  final skipPassed = args.contains('--skip-passed');
  final clearCache = args.contains('--clear-cache');
  final forceAll = args.contains('--force');

  if (args.contains('--help')) {
    _printHelp();
    exit(0);
  }

  // 清空缓存
  if (clearCache) {
    TestCache.clear();
    print('${_green}✅ 缓存已清空$_reset');
    exit(0);
  }

  // 获取当前 commit
  final currentCommit = await TestCache.getCurrentCommit();

  // 加载缓存
  final cache = TestCache.load();

  // 筛选测试
  var testsToRun = allTests.where((t) {
    if (category != null && t.category != category) return false;
    if (quickOnly && !t.isQuick) return false;
    return true;
  }).toList();

  if (testsToRun.isEmpty) {
    print('${_red}没有匹配的测试用例$_reset');
    exit(1);
  }

  _printHeader(testsToRun.length, category, quickOnly, skipPassed, currentCommit, cache.passedCount);

  final results = <TestResult>[];
  final startTime = DateTime.now();
  var skippedCount = 0;

  for (var i = 0; i < testsToRun.length; i++) {
    final test = testsToRun[i];

    // 检查是否可以跳过
    if (skipPassed && !forceAll && cache.isPassed(test.path, currentCommit)) {
      stdout.write('[${i + 1}/${testsToRun.length}] ${test.category}/${test.name} ... ');
      print('${_gray}⏭️  跳过 (已通过)$_reset');
      skippedCount++;
      results.add(TestResult(
        testCase: test,
        passed: true,
        exitCode: 0,
        duration: Duration.zero,
        skipped: true,
      ));
      continue;
    }

    final result = await _runTest(test, i + 1, testsToRun.length);
    results.add(result);

    // 更新缓存
    if (result.passed) {
      cache.markPassed(test.path, currentCommit);
    } else {
      cache.markFailed(test.path, currentCommit);
    }

    if (!result.passed && stopOnFail) {
      print('\n${_red}测试失败，停止执行$_reset');
      break;
    }
  }

  // 保存缓存
  cache.save();

  final totalDuration = DateTime.now().difference(startTime);

  _printSummary(results, totalDuration, skippedCount);

  // 退出码
  final failed = results.where((r) => !r.passed).length;
  exit(failed > 0 ? 1 : 0);
}

String? _getArg(List<String> args, String name) {
  for (var i = 0; i < args.length - 1; i++) {
    if (args[i] == name) return args[i + 1];
  }
  return null;
}

void _printHelp() {
  print('''
$_bold功能测试套件运行器$_reset

用法:
  dart run_all_tests.dart [选项]

选项:
  --help          显示帮助
  --quick         只运行快速测试（基础功能）
  --category X    只运行指定分类的测试
  --stop-on-fail  遇到失败立即停止
  --skip-passed   跳过当前 commit 已通过的测试 ⭐
  --force         强制运行所有测试（忽略缓存）
  --clear-cache   清空测试缓存

分类:
  connection  连接测试
  discovery   服务发现
  presence    在线状态
  roster      联系人
  chat        单聊
  groupchat   群聊
  upload      文件上传

示例:
  dart run_all_tests.dart --quick
  dart run_all_tests.dart --skip-passed        # 只运行失败/新增的测试
  dart run_all_tests.dart --category chat
  dart run_all_tests.dart --category chat --stop-on-fail
  dart run_all_tests.dart --clear-cache        # 清空缓存重新测试
''');
}

void _printHeader(int count, String? category, bool quickOnly, bool skipPassed, String commit, int cachedCount) {
  print('');
  print('$_bold$_cyan════════════════════════════════════════════════════════════════$_reset');
  print('$_bold$_cyan  WHIXP 功能测试套件$_reset');
  print('$_bold$_cyan════════════════════════════════════════════════════════════════$_reset');
  print('');
  print('测试数量: $count');
  print('Git Commit: $commit');
  if (category != null) print('分类筛选: $category');
  if (quickOnly) print('模式: 快速测试');
  if (skipPassed) print('跳过模式: 已通过的测试将被跳过 (缓存: $cachedCount 条)');
  print('');
  print('$_bold开始测试...$_reset');
  print('');
}

Future<TestResult> _runTest(TestCase test, int index, int total) async {
  final testPath = 'test/vendor/whixp/functional/${test.path}';

  stdout.write('[$index/$total] ${test.category}/${test.name} ... ');

  final stopwatch = Stopwatch()..start();

  try {
    final result = await Process.run(
      'dart',
      [testPath],
      workingDirectory: Directory.current.path,
    );

    stopwatch.stop();
    final passed = result.exitCode == 0;

    if (passed) {
      print('$_green✅ 通过$_reset (${stopwatch.elapsedMilliseconds}ms)');
    } else {
      print('$_red❌ 失败$_reset (exit: ${result.exitCode})');
      // 打印错误摘要
      final stderr = result.stderr.toString();
      if (stderr.isNotEmpty) {
        final lines = stderr.split('\n').take(5).join('\n');
        print('   ${_red}$lines$_reset');
      }
    }

    return TestResult(
      testCase: test,
      passed: passed,
      exitCode: result.exitCode,
      duration: stopwatch.elapsed,
      error: passed ? null : result.stderr.toString(),
    );
  } catch (e) {
    stopwatch.stop();
    print('$_red❌ 异常$_reset');
    print('   ${_red}$e$_reset');

    return TestResult(
      testCase: test,
      passed: false,
      exitCode: -1,
      duration: stopwatch.elapsed,
      error: e.toString(),
    );
  }
}

void _printSummary(List<TestResult> results, Duration totalDuration, [int skippedCount = 0]) {
  final passed = results.where((r) => r.passed).length;
  final failed = results.where((r) => !r.passed).length;
  final actualRun = results.where((r) => !r.skipped).length;
  final total = results.length;

  print('');
  print('$_bold$_cyan════════════════════════════════════════════════════════════════$_reset');
  print('$_bold  测试结果汇总$_reset');
  print('$_bold$_cyan════════════════════════════════════════════════════════════════$_reset');
  print('');

  // 按分类统计
  final categories = results.map((r) => r.testCase.category).toSet();
  for (final cat in categories) {
    final catResults = results.where((r) => r.testCase.category == cat);
    final catPassed = catResults.where((r) => r.passed).length;
    final catSkipped = catResults.where((r) => r.skipped).length;
    final catTotal = catResults.length;
    final icon = catPassed == catTotal ? '✅' : '❌';
    final skipInfo = catSkipped > 0 ? ' ${_gray}($catSkipped 跳过)$_reset' : '';
    print('  $icon $cat: $catPassed/$catTotal$skipInfo');
  }

  print('');
  print('$_bold总计: $passed/$total 通过$_reset');
  if (skippedCount > 0) {
    print('${_gray}跳过: $skippedCount 个 (已缓存通过)$_reset');
    print('${_gray}实际运行: $actualRun 个$_reset');
  }
  print('耗时: ${totalDuration.inSeconds}s');

  // 失败详情
  if (failed > 0) {
    print('');
    print('$_bold${_red}失败的测试:$_reset');
    for (final result in results.where((r) => !r.passed)) {
      print('  ❌ ${result.testCase.category}/${result.testCase.name}');
    }
  }

  print('');
  if (failed == 0) {
    print('$_bold${_green}🎉 所有测试通过！$_reset');
  } else {
    print('$_bold${_red}⚠️  有 $failed 个测试失败$_reset');
  }
  print('');
}
