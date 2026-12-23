// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:async';
import 'dart:developer';
import 'dart:io' show Platform;

import 'package:file/file.dart';
import 'package:logging/logging.dart';
import 'package:meta/meta.dart';

import '../dependencies_hash_file/dependencies_hash_file.dart';
import '../utils/run_process.dart';
import 'failure.dart';
import 'hook_io.dart';
import 'result.dart';

/// Compiles hook Dart scripts to kernel and caches the resulting `.dill`.
final class HookCompiler {
  final Uri dartExecutable;
  final Uri packageConfigUri;
  final Logger logger;

  HookCompiler({
    required this.dartExecutable,
    required this.packageConfigUri,
    required this.logger,
  });

  /// Compiles the hook at [scriptUri] to kernel inside [buildDirUri] and caches
  /// the kernel.
  ///
  /// If any of the Dart source files or the package config changed after the
  /// last time the kernel file was compiled, the kernel file is recompiled.
  /// Otherwise a cached version is used.
  ///
  /// Due to some OSes only providing last-modified timestamps with second
  /// precision, the kernel compilation cache might be considered stale if the
  /// last modification and the kernel compilation happened within one second of
  /// each other. We err on the side of caution, rather recompiling one time too
  /// many than not recompiling when recompilation should have happened.
  ///
  /// It does not reuse the cached kernel for different inputs due to reentrancy
  /// requirements. For more info see:
  /// https://github.com/dart-lang/native/issues/1319
  ///
  /// TODO(https://github.com/dart-lang/native/issues/1578): Compile only once
  /// instead of per input. This requires more locking.
  Future<
    Result<
      (File kernelFile, DependenciesHashFile cacheFile, bool didCompile),
      HooksRunnerFailure
    >
  >
  compileHookForPackageCached({
    required FileSystem fileSystem,
    required String packageName,
    required Uri buildDirUri,
    required Uri scriptUri,
    required TimelineTask task,
    String failureHeader = 'Building native assets',
    Duration? timeout,
  }) => timeAsync(
    task,
    '_compileHookForPackageCached',
    arguments: {'scriptUri': scriptUri.toFilePath(), 'package': packageName},
    () async {
      final environmentForCaching = <String, String>{
        // Don't invalidate cache with environment changes.
        // If the Dart version changed, recompile.
        'DART_VERSION': Platform.version,
      };
      final kernelFile = fileSystem.file(buildDirUri.resolve('hook.dill'));
      final depFile = fileSystem.file(buildDirUri.resolve('hook.dill.d'));
      final dependenciesHashFile = buildDirUri.resolve(
        'hook.dependencies_hash_file.json',
      );
      final dependenciesHashes = DependenciesHashFile(
        fileSystem,
        fileUri: dependenciesHashFile,
        task: task,
      );
      final lastModifiedCutoffTime = DateTime.now();
      var mustCompile = false;
      if (!await kernelFile.exists() || !await dependenciesHashes.exists()) {
        mustCompile = true;
      } else {
        final outdatedDependency = await dependenciesHashes
            .findOutdatedDependency(environmentForCaching);
        if (outdatedDependency != null) {
          mustCompile = true;
          logger.info(
            'Recompiling ${scriptUri.toFilePath()}. $outdatedDependency',
          );
        }
      }

      if (!mustCompile) {
        return Success((kernelFile, dependenciesHashes, false));
      }

      // Invalidate any previous cache entry before recompiling so a timeout,
      // failure, or partial `.dill` (for example, if cleanup fails on Windows)
      // cannot cause a stale cache hit on the next run.
      if (await dependenciesHashes.exists()) {
        await dependenciesHashes.delete();
      }

      final compileResult = await _compileHookForPackage(
        fileSystem: fileSystem,
        packageName: packageName,
        scriptUri: scriptUri,
        kernelFile: kernelFile,
        depFile: depFile,
        task: task,
        failureHeader: failureHeader,
        timeout: timeout,
      );
      if (compileResult.isFailure) {
        return compileResult.asFailure;
      }

      final dartSources = await _readDepFile(depFile);

      final modifiedDuringBuild = await dependenciesHashes.updateHashes(
        [
          ...dartSources.where(
            (e) => e != packageConfigUri && !_isImmutable(e),
          ),
          packageConfigUri,
        ],
        lastModifiedCutoffTime,
        environmentForCaching,
      );
      if (modifiedDuringBuild != null) {
        logger.severe(
          'File modified during build: '
          '${modifiedDuringBuild.toFilePath()}. '
          'Build must be rerun.',
        );
      }
      return Success((kernelFile, dependenciesHashes, true));
    },
  );

  // TODO(https://github.com/dart-lang/pub/issues/4577): Use immutability bit
  // when available.
  static bool _isImmutable(Uri e) =>
      e.toFilePath(windows: false).contains('/hosted/pub.dev/');

  Future<Result<void, HooksRunnerFailure>> _compileHookForPackage({
    required FileSystem fileSystem,
    required String packageName,
    required Uri scriptUri,
    required File kernelFile,
    required File depFile,
    required TimelineTask task,
    required String failureHeader,
    Duration? timeout,
  }) => timeAsync(
    task,
    '_compileHookForPackage',
    arguments: {'package': packageName},
    () async {
      final compileArguments = [
        'compile',
        'kernel',
        '--packages=${packageConfigUri.toFilePath()}',
        '--output=${kernelFile.path}',
        '--depfile=${depFile.path}',
        scriptUri.toFilePath(),
      ];
      final workingDirectory = packageConfigUri.resolve('../');
      final RunProcessResult compileResult;
      try {
        compileResult = await runProcess(
          filesystem: fileSystem,
          workingDirectory: workingDirectory,
          executable: dartExecutable,
          arguments: compileArguments,
          logger: logger,
          includeParentEnvironment: true,
          timeout: timeout,
          task: task,
        );
      } on TimeoutException {
        for (final file in [depFile, kernelFile]) {
          try {
            if (await file.exists()) {
              await file.delete();
            }
          } on FileSystemException catch (e) {
            logger.warning('Failed to delete ${file.path} after timeout: $e');
          }
        }
        rethrow;
      }
      if (compileResult.exitCode != 0) {
        final commandString = formatCommandString(
          workingDirectory: workingDirectory,
          currentDirectory: fileSystem.currentDirectory.uri,
          executable: dartExecutable,
          arguments: compileArguments,
        );
        logger.severe('''
$failureHeader for package:$packageName failed.
Compilation of hook returned with exit code: ${compileResult.exitCode}.
To reproduce run:
$commandString
stderr:
${compileResult.stderr}
stdout:
${compileResult.stdout}
        ''');
        if (await depFile.exists()) {
          await depFile.delete();
        }
        if (await kernelFile.exists()) {
          await kernelFile.delete();
        }
        return const Failure(HooksRunnerFailure.hookRun);
      }
      return const Success(null);
    },
  );
}

/// Parses depfile contents.
///
/// Format: `path/to/my.dill: path/to/my.dart, path/to/more.dart`
///
/// However, the spaces in paths are escaped with backslashes, and the
/// backslashes are escaped with backslashes:
///
/// ```dart
/// String _escapePath(String path) {
///   return path.replaceAll('\\', '\\\\').replaceAll(' ', '\\ ');
/// }
/// ```
@internal
List<String> parseDepFileInputs(String contents) {
  final output = contents.substring(0, contents.indexOf(': '));
  contents = contents.substring(output.length + ': '.length).trim();
  final pathsEscaped = _splitOnNonEscapedSpaces(contents);
  return pathsEscaped.map(_unescapeDepsPath).toList();
}

String _unescapeDepsPath(String path) =>
    path.replaceAll(r'\ ', ' ').replaceAll(r'\\', r'\');

List<String> _splitOnNonEscapedSpaces(String contents) {
  var index = 0;
  final result = <String>[];
  while (index < contents.length) {
    final start = index;
    while (index < contents.length) {
      final u = contents.codeUnitAt(index);
      if (u == ' '.codeUnitAt(0)) {
        break;
      }
      if (u == r'\'.codeUnitAt(0)) {
        index++;
        if (index == contents.length) {
          throw const FormatException('malformed, ending with backslash');
        }
        final v = contents.codeUnitAt(index);
        assert(v == ' '.codeUnitAt(0) || v == r'\'.codeUnitAt(0));
      }
      index++;
    }
    result.add(contents.substring(start, index));
    index++;
  }
  return result;
}

Future<List<Uri>> _readDepFile(File depFile) async {
  final depFileContents = await depFile.readAsString();
  final dartSources = parseDepFileInputs(depFileContents);
  return dartSources.map(Uri.file).toList();
}
