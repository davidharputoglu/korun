import 'dart:async';
import 'dart:io';

class ElevatedRunResult {
  const ElevatedRunResult(this.exitCode, this.stdout, this.stderr);

  final int exitCode;
  final String stdout;
  final String stderr;
}

class SystemHelper {
  /// Checks if a command is available in PATH.
  static Future<bool> hasCommand(String name) async {
    try {
      final result = await Process.run('sh', [
        '-c',
        'command -v "\$1" >/dev/null 2>&1',
        'sh',
        name,
      ]).timeout(const Duration(seconds: 3));
      return result.exitCode == 0;
    } catch (_) {
      return false;
    }
  }

  /// Runs a shell script as root with pkexec (graphical password prompt).
  /// Returns null when pkexec is not installed.
  static Future<ElevatedRunResult?> runElevated(
    String script, {
    Duration timeout = const Duration(seconds: 120),
  }) async {
    if (!await hasCommand('pkexec')) return null;
    try {
      final process = await Process.start('pkexec', ['sh', '-c', script]);
      final stdoutBuffer = StringBuffer();
      final stderrBuffer = StringBuffer();
      final stdoutDone = process.stdout
          .transform(systemEncoding.decoder)
          .listen(stdoutBuffer.write)
          .asFuture<void>();
      final stderrDone = process.stderr
          .transform(systemEncoding.decoder)
          .listen(stderrBuffer.write)
          .asFuture<void>();
      int code;
      try {
        code = await process.exitCode.timeout(timeout);
      } on TimeoutException {
        process.kill(ProcessSignal.sigkill);
        return const ElevatedRunResult(124, '', 'Operation timed out');
      }
      await Future.wait<void>([stdoutDone, stderrDone]).timeout(
        const Duration(seconds: 2),
        onTimeout: () => const [],
      );
      return ElevatedRunResult(
        code,
        stdoutBuffer.toString(),
        stderrBuffer.toString(),
      );
    } catch (error) {
      return ElevatedRunResult(1, '', '$error');
    }
  }
}
