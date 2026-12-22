// Copyright (c) 2023, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';

import 'package:process/process.dart';

/// Extracts the environment variables set by [batchFile].
///
/// If provided, passes [arguments] to the batch file invocation.
///
/// Throws a [ProcessException] if running [batchFile] fails.
///
/// The batch file is run through [processManager], which allows the process
/// invocation to be mocked out in tests.
///
/// Note: needs to run [batchFile] to extract the modifications to the
/// environment variables.
Future<Map<String, String>> environmentFromBatchFile(
  Uri batchFile, {
  List<String> arguments = const [],
  ProcessManager processManager = const LocalProcessManager(),
}) async {
  final fileName = batchFile.pathSegments.last;
  final dir = batchFile.resolve('.');
  const separator = '=======';
  final processResult = await processManager.run(
    // [ProcessManager.run] takes the executable and its arguments as a single
    // list, with the first element treated as the executable.
    //
    // Invoke `cmd.exe` directly with `runInShell: false` and pass each shell
    // token as a separate argument: Dart 3.15+ (dart-lang/sdk#65014) rejects
    // passing a full shell command line as `executable` with `runInShell: true`
    // and escapes shell metacharacters like `&&` and `>` when `runInShell` is
    // `true`.
    //
    // Run the batch file as `.\$fileName`: cmd.exe doesn't search the working
    // directory for a bare command name if `NoDefaultCurrentDirectoryInExePath`
    // is set.
    [
      _cmdExecutable(),
      '/d',
      '/c',
      'set',
      '&&',
      'echo',
      separator,
      '&&',
      '.\\$fileName',
      ...arguments,
      '>',
      'nul',
      '&&',
      'set',
    ],
    workingDirectory: dir.toFilePath(),
  );
  if (processResult.exitCode != 0) {
    throw ProcessException(
      batchFile.toFilePath(),
      arguments,
      'Failed to extract the environment from the batch file.\n'
      "Exit code: '${processResult.exitCode}'.\n"
      "stderr: '${(processResult.stderr as String).trim()}'.",
      processResult.exitCode,
    );
  }
  final resultSplit = (processResult.stdout as String).split(separator);
  assert(resultSplit.length == 2);
  final unmodifiedParsed = _parseDefines(resultSplit.first.trim());
  final modifiedParsed = _parseDefines(resultSplit[1].trim());
  final result = <String, String>{};
  for (final entry in modifiedParsed.entries) {
    final key = entry.key;
    final value = entry.value;
    if (!unmodifiedParsed.containsKey(key) || value != unmodifiedParsed[key]) {
      result[key] = value;
    }
  }
  return result;
}

/// Returns the path to `cmd.exe`, matching `dart:io`'s
/// `%WINDIR%\System32\cmd.exe` lookup when `WINDIR` or `SystemRoot` is set
/// (both are preserved in filtered hook environments), and falling back to
/// `cmd.exe`.
String _cmdExecutable() {
  for (final key in const ['WINDIR', 'SystemRoot']) {
    final value = Platform.environment[key];
    if (value != null && value.isNotEmpty) {
      final trailing = value.endsWith(r'\') || value.endsWith('/') ? '' : r'\';
      return '$value${trailing}System32\\cmd.exe';
    }
  }
  return 'cmd.exe';
}

/// Parses a string of defines.
///
/// Expected format is separate lines of `KEY=value`.
///
/// Ensures it doesn't return empty keys.
Map<String, String> _parseDefines(String defines) {
  final result = <String, String>{};
  final lines = defines.trim().split('\r\n');
  for (final line in lines) {
    if (line.isEmpty) continue;
    final lineSplit = line.split('=');
    final key = lineSplit.first;
    final value = lineSplit.skip(1).join('=');
    result[key] = value;
  }
  return result;
}
