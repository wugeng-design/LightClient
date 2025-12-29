/// 子进程测试协调器
///
/// 解决 whixp Transport 单例问题：通过双进程方式运行双客户端测试
///
/// 使用方式：
/// ```dart
/// final result = await SubprocessTest.run(
///   receiverScript: 'chat/receiver_subprocess.dart',
///   senderScript: 'chat/sender_subprocess.dart',
///   timeout: Duration(seconds: 30),
/// );
/// exit(result.success ? 0 : 1);
/// ```

import 'dart:async';
import 'dart:io';

/// 子进程测试结果
class SubprocessTestResult {
  final bool success;
  final String? output;
  final String? error;
  final Duration duration;

  SubprocessTestResult({
    required this.success,
    this.output,
    this.error,
    required this.duration,
  });
}

/// 子进程测试协调器
class SubprocessTest {
  /// 运行双进程测试（使用 shell 脚本方式）
  ///
  /// [receiverScript] 接收端脚本路径（相对于 functional/）
  /// [senderScript] 发送端脚本路径
  /// [receiverTimeout] 接收端超时
  /// [senderDelay] 发送端启动延迟
  /// [args] 额外参数
  /// [useFullJid] 是否使用 Full JID 协调（解决共享账号问题）
  static Future<SubprocessTestResult> run({
    required String receiverScript,
    required String senderScript,
    int receiverTimeout = 40,
    int senderDelay = 12,
    List<String> args = const [],
    bool useFullJid = false,
  }) async {
    final stopwatch = Stopwatch()..start();

    final argsStr = args.join(' ');
    final basePath = 'test/vendor/whixp/functional';

    // JID 文件路径（用于 Full JID 协调）
    final jidFile = useFullJid ? '/tmp/whixp_test_jid_${DateTime.now().millisecondsSinceEpoch}.txt' : '';
    final jidArg = useFullJid ? '--jid-file $jidFile' : '';

    // 使用 shell 命令运行双进程
    final script = '''
# 清理可能的僵尸进程
pkill -f "dart.*${receiverScript.split('/').last}" 2>/dev/null || true
sleep 1

# 清理 JID 文件
${useFullJid ? 'rm -f $jidFile' : ''}

# 启动接收端
dart $basePath/$receiverScript --timeout $receiverTimeout $jidArg $argsStr &
RECEIVER_PID=\$!

# 等待接收端连接${useFullJid ? '并写入 JID 文件' : ''}
sleep $senderDelay

# 启动发送端
dart $basePath/$senderScript $jidArg $argsStr
SENDER_EXIT=\$?

# 等待接收端完成
wait \$RECEIVER_PID
RECEIVER_EXIT=\$?

# 清理 JID 文件
${useFullJid ? 'rm -f $jidFile' : ''}

# 返回结果
if [ \$RECEIVER_EXIT -eq 0 ] && [ \$SENDER_EXIT -eq 0 ]; then
  exit 0
else
  exit 1
fi
''';

    try {
      final result = await Process.run(
        'bash',
        ['-c', script],
        workingDirectory: Directory.current.path,
      );

      stopwatch.stop();

      final success = result.exitCode == 0;
      final output = '${result.stdout}\n${result.stderr}';

      return SubprocessTestResult(
        success: success,
        output: output,
        error: success ? null : output,
        duration: stopwatch.elapsed,
      );
    } catch (e) {
      stopwatch.stop();
      return SubprocessTestResult(
        success: false,
        error: e.toString(),
        duration: stopwatch.elapsed,
      );
    }
  }

  /// 从参数获取信号文件路径（保留用于子脚本）
  static String? getSignalPath(List<String> args, String name) {
    for (var i = 0; i < args.length - 1; i++) {
      if (args[i] == name) return args[i + 1];
    }
    return null;
  }

  /// 标记就绪（保留用于子脚本）
  static void signalReady(String filePath) {
    File(filePath).writeAsStringSync('READY');
  }

  /// 标记完成（保留用于子脚本）
  static void signalDone(String filePath, {bool success = true}) {
    File(filePath).writeAsStringSync(success ? 'DONE' : 'FAIL');
  }
}
