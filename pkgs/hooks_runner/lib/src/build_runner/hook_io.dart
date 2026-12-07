// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:convert';
import 'dart:developer';

import 'package:file/file.dart';
import 'package:hooks/hooks.dart';
import 'package:logging/logging.dart';
import 'package:package_config/package_config.dart';

import '../package_layout/package_layout.dart';
import 'build_planner.dart';
import 'failure.dart';
import 'result.dart';

/// Indented JSON encoder shared when writing hook `input.json` files.
const hookJsonEncoder = JsonEncoder.withIndent('  ');

/// Wraps [function] in a `TimelineTask.start` / `finish` pair on [task].
Future<T> timeAsync<T>(
  TimelineTask task,
  String name,
  Future<T> Function() function, {
  Map<String, Object>? arguments,
}) async {
  task.start(name, arguments: arguments);
  try {
    return await function();
  } finally {
    task.finish();
  }
}

/// Formats a command invocation for copy-paste reproduction in logs.
String formatCommandString({
  required Uri workingDirectory,
  required Uri currentDirectory,
  required Uri executable,
  required List<String> arguments,
}) {
  final printWorkingDir = workingDirectory != currentDirectory;
  return [
    if (printWorkingDir) '(cd ${workingDirectory.toFilePath()};',
    executable.toFilePath(),
    ...arguments.map((a) => a.contains(' ') ? "'$a'" : a),
    if (printWorkingDir) ')',
  ].join(' ');
}

/// Creates a detached logger forwarding records to [logger] while appending
/// output to `stdout.txt` and `stderr.txt` inside [buildDirUri].
Future<Logger> createFileStreamingLogger({
  required FileSystem fileSystemUntraced,
  required Logger logger,
  required Uri buildDirUri,
}) async {
  final stdoutFile = fileSystemUntraced.file(
    buildDirUri.resolve('stdout.txt'),
  );
  await stdoutFile.writeAsString('');
  final stderrFile = fileSystemUntraced.file(
    buildDirUri.resolve('stderr.txt'),
  );
  await stderrFile.writeAsString('');
  final wrappedLogger = Logger.detached('')
    ..level = Level.ALL
    ..onRecord.listen((record) async {
      logger.log(record.level, record.message);
      if (record.level <= Level.INFO) {
        await stdoutFile.writeAsString(
          '${record.message}\n',
          mode: FileMode.append,
        );
      } else {
        await stderrFile.writeAsString(
          '${record.message}\n',
          mode: FileMode.append,
        );
      }
    });
  return wrappedLogger;
}

/// Reads and JSON-decodes a hook's `output.json` object.
Future<Result<Map<String, Object?>, HooksRunnerFailure>> readOutputJsonFromUri({
  required File hookOutputFile,
  required String packageName,
  required Logger logger,
  String failureHeader = 'Building assets',
}) async {
  final String fileContents;
  try {
    fileContents = await hookOutputFile.readAsString();
  } on FileSystemException catch (e) {
    logger.severe('''
$failureHeader for package:$packageName failed.
Error reading ${hookOutputFile.uri.toFilePath()}.

${e.message}''');
    return const Failure(HooksRunnerFailure.hookRun);
  }
  logger.info('output.json contents:\n$fileContents');
  try {
    final decoded = jsonDecode(fileContents);
    if (decoded is! Map<String, Object?>) {
      throw const FormatException('Expected a JSON object.');
    }
    return Success(decoded);
  } on FormatException catch (e) {
    logger.severe('''
$failureHeader for package:$packageName failed.
${hookOutputFile.uri.toFilePath()} contained a format error.

Contents: $fileContents.
${e.message}''');
    return const Failure(HooksRunnerFailure.hookRun);
  }
}

/// Logs validation errors as bulleted `severe` records.
void printValidationErrors(
  Logger logger,
  String message,
  ValidationErrors errors,
) {
  assert(errors.isNotEmpty);
  logger.severe(message);
  for (final error in errors) {
    logger.severe('- $error');
  }
}

/// Finds all packages in [packageGraph] whose root contains
/// `hook/[scriptName]`, sorted by package name.
///
/// When [cache] is provided, individual `exists()` results are read from and
/// written to it keyed by `(packageName, scriptName)`.
Future<List<Package>> findPackagesWithHookScript({
  required PackageLayout packageLayout,
  required PackageGraph packageGraph,
  required FileSystem fileSystem,
  required Logger logger,
  required String scriptName,
  Map<(String, String), bool>? cache,
}) async {
  final result = <Package>[];
  final watch = Stopwatch()..start();
  var checkedCount = 0;
  for (final packageName in packageGraph.vertices) {
    final package = packageLayout.packageConfig[packageName];
    if (package == null || package.root.scheme != 'file') {
      continue;
    }
    final key = (packageName, scriptName);
    var exists = cache?[key];
    if (exists == null) {
      checkedCount++;
      exists = await fileSystem
          .file(package.root.resolve('hook/').resolve(scriptName))
          .exists();
      if (cache != null) cache[key] = exists;
    }
    if (exists) {
      result.add(package);
    }
  }
  result.sort((a, b) => a.name.compareTo(b.name));
  watch.stop();
  if (checkedCount > 0) {
    logger.finest(
      'Checking $checkedCount packages for hook/$scriptName '
      'took ${watch.elapsedMilliseconds} ms.',
    );
  }
  return result;
}
