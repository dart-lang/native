// Copyright (c) 2023, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:async';
import 'dart:convert';
import 'dart:developer';
import 'dart:io'
    show Platform, Process, ProcessException, ProcessResult, ProcessSignal;

import 'package:file/file.dart';
import 'package:logging/logging.dart';

/// Runs a [Process].
///
/// [executable] must be an absolute path. Relative paths and `PATH` lookup are
/// not supported. On Windows, [executable] must also include a file extension
/// (for example `.exe`); `PATHEXT` lookup is not supported.
///
/// Supports [executable] paths and [arguments] that contain spaces. Never runs
/// through a shell, so Windows `cmd.exe` quote-stripping does not apply.
///
/// Closes the child process's `stdin` immediately so subprocesses that read
/// from `stdin` receive EOF instead of hanging.
///
/// If [logger] is provided, stream stdout and stderr to it.
///
/// If [captureOutput], captures stdout and stderr.
///
/// If [timeout] is provided and the process does not complete within [timeout],
/// the process is killed and a [TimeoutException] is thrown.
Future<RunProcessResult> runProcess({
  required FileSystem filesystem,
  required Uri executable,
  List<String> arguments = const [],
  Uri? workingDirectory,
  Map<String, String>? environment,
  bool includeParentEnvironment = true,
  required Logger? logger,
  bool captureOutput = true,
  int expectedExitCode = 0,
  bool throwOnUnexpectedExitCode = false,
  Duration? timeout,
  TimelineTask? task,
}) async {
  _validateExecutable(executable);

  final printWorkingDir =
      workingDirectory != null &&
      workingDirectory != filesystem.currentDirectory.uri;
  String quoteIfSpaced(String s) => s.contains(' ') ? '"$s"' : s;
  final commandString = [
    if (printWorkingDir) '(cd ${workingDirectory.toFilePath()};',
    ...?environment?.entries.map((entry) => '${entry.key}=${entry.value}'),
    quoteIfSpaced(executable.toFilePath()),
    ...arguments.map(quoteIfSpaced),
    if (printWorkingDir) ')',
  ].join(' ');
  logger?.info('Running `$commandString`.');
  task?.start(
    'Process.run',
    arguments: {
      'executable': executable.toFilePath(),
      'arguments': arguments,
      'workingDirectory': ?workingDirectory?.toFilePath(),
      'environment': ?environment,
    },
  );
  try {
    if (timeout != null && timeout <= Duration.zero) {
      throw TimeoutException(
        "Process timed out before starting: '$commandString'.",
        timeout,
      );
    }
    final stdoutBuffer = StringBuffer();
    final stderrBuffer = StringBuffer();
    final process = await Process.start(
      executable.toFilePath(),
      arguments,
      workingDirectory: workingDirectory?.toFilePath(),
      environment: environment,
      includeParentEnvironment: includeParentEnvironment,
      // Never run through a shell. On Windows, running an executable through
      // `cmd.exe /c` mangles the command line when more than one argument is
      // quoted (cmd strips the outer quotes when the line contains more than
      // two quote characters), which breaks any invocation whose executable
      // and arguments contain spaces.
    );

    // Close stdin immediately so hooks and child processes that attempt to
    // read from stdin receive EOF instead of hanging indefinitely. Ignore
    // errors (for example, broken pipe) if the process has already exited.
    final stdinClosed = process.stdin.close().catchError((Object _) {});

    // Dart subprocesses write UTF-8 to pipes, also on Windows. Decode the
    // stream rather than individual chunks, which can split a character.
    final stdoutSub = process.stdout.transform(utf8.decoder).listen((decoded) {
      logger?.fine(decoded);
      if (captureOutput) {
        stdoutBuffer.write(decoded);
      }
    });
    final stderrSub = process.stderr.transform(utf8.decoder).listen((decoded) {
      logger?.severe(decoded);
      if (captureOutput) {
        stderrBuffer.write(decoded);
      }
    });

    final processDone = (
      process.exitCode,
      stdoutSub.asFuture<void>(),
      stderrSub.asFuture<void>(),
      stdinClosed,
    ).wait;

    final int exitCode;
    if (timeout == null) {
      (exitCode, _, _, _) = await processDone;
    } else {
      final resultCompleter = Completer<int?>();
      unawaited(
        processDone.then(
          (result) {
            if (!resultCompleter.isCompleted) {
              resultCompleter.complete(result.$1);
            }
          },
          onError: (Object error, StackTrace stackTrace) {
            if (!resultCompleter.isCompleted) {
              resultCompleter.completeError(error, stackTrace);
            }
          },
        ),
      );
      final timer = Timer(timeout, () {
        if (!resultCompleter.isCompleted) {
          process.kill();
          unawaited(stdoutSub.cancel().catchError((Object _) {}));
          unawaited(stderrSub.cancel().catchError((Object _) {}));
          resultCompleter.complete(null);
        }
      });
      final int? maybeExitCode;
      try {
        maybeExitCode = await resultCompleter.future;
      } finally {
        timer.cancel();
      }
      if (maybeExitCode == null) {
        // Wait briefly for the killed process to terminate so file handles are
        // released (important on Windows), escalating to SIGKILL if needed.
        try {
          await process.exitCode.timeout(const Duration(seconds: 1));
        } on TimeoutException {
          process.kill(ProcessSignal.sigkill);
          unawaited(process.exitCode.catchError((Object _) => -1));
        }
        throw TimeoutException(
          "Process timed out after $timeout: '$commandString'.",
          timeout,
        );
      }
      exitCode = maybeExitCode;
    }
    final result = RunProcessResult(
      pid: process.pid,
      command: commandString,
      exitCode: exitCode,
      stdout: stdoutBuffer.toString(),
      stderr: stderrBuffer.toString(),
    );
    if (throwOnUnexpectedExitCode && expectedExitCode != exitCode) {
      throw ProcessException(
        executable.toFilePath(),
        arguments,
        "Full command string: '$commandString'.\n"
        "Exit code: '$exitCode'.\n"
        'For the output of the process check the logger output.',
      );
    }
    return result;
  } finally {
    task?.finish();
  }
}

void _validateExecutable(Uri executable) {
  if (!executable.isAbsolute) {
    throw ArgumentError.value(
      executable,
      'executable',
      'Must be an absolute path. Relative paths and PATH lookup are not '
          'supported.',
    );
  }
  // Without a shell, Windows does not apply PATHEXT, so callers must pass the
  // real file name including its extension (e.g. `dart.exe`, not `dart`).
  if (Platform.isWindows && !_hasFileExtension(executable.toFilePath())) {
    throw ArgumentError.value(
      executable,
      'executable',
      'Must include a file extension (e.g. .exe). PATHEXT lookup is not '
          'supported.',
    );
  }
}

bool _hasFileExtension(String filePath) {
  final basename = filePath.replaceAll('\\', '/').split('/').last;
  final dot = basename.lastIndexOf('.');
  return dot > 0 && dot < basename.length - 1;
}

/// Drop in replacement of [ProcessResult].
class RunProcessResult {
  final int pid;

  final String command;

  final int exitCode;

  final String stderr;

  final String stdout;

  RunProcessResult({
    required this.pid,
    required this.command,
    required this.exitCode,
    required this.stderr,
    required this.stdout,
  });

  // coverage:ignore-start
  @override
  String toString() =>
      '''command: $command
exitCode: $exitCode
stdout: $stdout
stderr: $stderr''';
  // coverage:ignore-end
}
