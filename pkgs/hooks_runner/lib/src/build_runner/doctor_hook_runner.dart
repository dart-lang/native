// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:async';
import 'dart:developer';
import 'dart:io' show Platform;

import 'package:file/file.dart';
import 'package:hooks/hooks.dart';
import 'package:logging/logging.dart';
import 'package:meta/meta.dart';
import 'package:package_config/package_config.dart';

import '../locking/locking.dart';
import '../model/doctor_result.dart';
import '../package_layout/package_layout.dart';
import '../utils/run_process.dart';
import 'build_planner.dart';
import 'failure.dart';
import 'hook_compiler.dart';
import 'hook_environment.dart';
import 'hook_io.dart';
import 'result.dart';
import 'tracing_file_system.dart';
import 'user_defines.dart';

const _doctorScriptName = 'doctor.dart';

/// Runs `hook/doctor.dart` diagnostic hooks across packages in a workspace.
///
/// Unlike build and link hooks run by `NativeAssetsBuildRunner`:
/// * Doctor hooks have no ordering or cross-package data flow, so cyclic
///   dependencies are allowed and all hooks run concurrently.
/// * Compilation (`hook.dill`) is cached, while hook execution is never cached
///   so diagnostics always inspect the live host environment.
/// * Individual hook failures (compile error, non-zero exit code, malformed or
///   invalid output) are converted into [DoctorValidationType.crash] entries
///   rather than aborting other packages' checks.
@experimental
final class DoctorHookRunner {
  final _task = TimelineTask();

  late final TracingFileSystem _fileSystem;

  final FileSystem _fileSystemUntraced;

  final Logger logger;

  /// Absolute path to the Dart executable.
  ///
  /// On Windows, must include the file extension (for example `.exe`).
  /// [Platform.resolvedExecutable] is a valid value.
  final Uri dartExecutable;

  final Duration singleHookTimeout;

  final Map<String, String> hookEnvironment;

  final UserDefines? userDefines;

  final PackageLayout packageLayout;

  late final HookCompiler _compiler = HookCompiler(
    dartExecutable: dartExecutable,
    packageConfigUri: packageLayout.packageConfigUri,
    logger: logger,
  );

  late final Future<LoadedUserDefines?> _loadedUserDefines = loadUserDefines(
    fileSystem: _fileSystem,
    userDefines: userDefines,
    task: _task,
  );

  late final Future<List<Package>> _packagesWithDoctorHooks = timeAsync(
    _task,
    'DoctorHookRunner.packagesWithDoctorHooks',
    () async {
      final packageGraph = await PackageGraph.loadForPackageLayout(
        fileSystem: _fileSystem,
        packageConfigUri: packageLayout.packageConfigUri,
        packageLayout: packageLayout,
      );
      final packages = await findPackagesWithHookScript(
        packageLayout: packageLayout,
        packageGraph: packageGraph,
        fileSystem: _fileSystem,
        logger: logger,
        scriptName: _doctorScriptName,
      );
      packages.sort((a, b) => a.name.compareTo(b.name));
      return packages;
    },
  );

  DoctorHookRunner({
    required this.logger,
    required this.dartExecutable,
    required FileSystem fileSystem,
    required this.packageLayout,
    Duration? singleHookTimeout,
    Map<String, String>? hookEnvironment,
    this.userDefines,
  }) : _fileSystemUntraced = fileSystem,
       singleHookTimeout = singleHookTimeout ?? const Duration(minutes: 5),
       hookEnvironment =
           hookEnvironment ??
           filteredEnvironment(includeHookEnvironmentVariable) {
    if (!dartExecutable.isAbsolute) {
      throw ArgumentError.value(
        dartExecutable,
        'dartExecutable',
        'Must be an absolute path.',
      );
    }
    _fileSystem = TracingFileSystem(fileSystem, _task);
  }

  /// Checks which packages in the dependency graph have `hook/doctor.dart`
  /// hooks, sorted alphabetically by package name.
  Future<List<String>> packagesWithDoctorHooks() async {
    final packages = await _packagesWithDoctorHooks;
    return [for (final package in packages) package.name];
  }

  /// Runs `hook/doctor.dart` hooks across all discovered packages concurrently.
  Future<Result<DoctorResult, HooksRunnerFailure>> run({
    List<DoctorProtocolExtension> extensions = const [],
  }) async => timeAsync(_task, 'DoctorHookRunner.run', () async {
    final packages = await _packagesWithDoctorHooks;
    if (packages.isEmpty) {
      return Success(DoctorResult());
    }

    final loadedUserDefines = await _loadedUserDefines;
    final userDefinesCheck = checkUserDefines(
      loadedUserDefines,
      logger: logger,
    );
    if (userDefinesCheck.isFailure) {
      return userDefinesCheck.asFailure;
    }

    // Give every extension the runner's logger before any other method is
    // invoked on it.
    for (final e in extensions) {
      e.setupLogger(logger);
    }

    final preparedHooks = <(DoctorInput, Uri)>[];
    for (final package in packages) {
      final buildDirUri = packageLayout.dartToolHooksRunner.resolve(
        '${package.name}/doctor/',
      );
      final buildDir = _fileSystem.directory(buildDirUri);
      if (!await buildDir.exists()) {
        await buildDir.create(recursive: true);
      }

      final inputBuilder = DoctorInputBuilder()
        ..setupDoctor(
          packageName: package.name,
          packageRoot: packageLayout.packageRoot(package.name),
          outputFile: buildDirUri.resolve('output.json'),
          userDefines: loadedUserDefines?[package.name],
        );
      for (final e in extensions) {
        e.setupDoctorInput(inputBuilder);
      }

      final input = inputBuilder.build();
      final errors = [
        ...await ProtocolBase.validateDoctorInput(input),
        for (final e in extensions) ...await e.validateDoctorInput(input),
      ];
      if (errors.isNotEmpty) {
        printValidationErrors(
          logger,
          'Doctor input for ${package.name} contains errors',
          errors,
        );
        return const Failure(HooksRunnerFailure.internal);
      }

      preparedHooks.add((input, buildDirUri));
    }

    final packageResults = await Future.wait([
      for (final (input, buildDirUri) in preparedHooks)
        () async {
          final stopwatch = Stopwatch()..start();
          final validations = await _runDoctorHookForPackage(
            input,
            buildDirUri,
          );
          stopwatch.stop();
          return PackageDoctorResult(
            packageName: input.packageName,
            validations: validations,
            duration: stopwatch.elapsed,
          );
        }(),
    ]);

    return Success(DoctorResult(packageResults: packageResults));
  });

  Future<List<DoctorValidationResult>> _runDoctorHookForPackage(
    DoctorInput input,
    Uri buildDirUri,
  ) {
    final hookTask = TimelineTask(parent: _task);
    final hookFileSystem = TracingFileSystem(_fileSystemUntraced, hookTask);
    return timeAsync(
      hookTask,
      '_runDoctorHookForPackage',
      arguments: {'package': input.packageName},
      () async => await runUnderDirectoriesLock(
        hookFileSystem,
        [buildDirUri],
        timeout: singleHookTimeout,
        logger: logger,
        () async {
          final hookCompileResult = await _compiler.compileHookForPackageCached(
            fileSystem: hookFileSystem,
            packageName: input.packageName,
            buildDirUri: buildDirUri,
            scriptUri: input.packageRoot.resolve('hook/$_doctorScriptName'),
            task: hookTask,
            failureHeader: 'Running doctor',
          );
          if (hookCompileResult.isFailure) {
            return [
              DoctorValidationResult(
                title: 'Doctor hook',
                type: DoctorValidationType.crash,
                statusInfo: 'hook/doctor.dart failed to compile',
                messages: [
                  DoctorValidationMessage.error(
                    'Compiling hook/doctor.dart for '
                    'package:${input.packageName} failed.',
                  ),
                ],
              ),
            ];
          }
          final (hookKernelFile, _, _) = hookCompileResult.success;

          final inputFile = buildDirUri.resolve('input.json');
          final inputFileContents = hookJsonEncoder.convert(input.json);
          logger.info('input.json contents:\n$inputFileContents');
          await hookFileSystem.file(inputFile).writeAsString(inputFileContents);
          final hookOutputUri = input.outputFile;
          final hookOutputFile = hookFileSystem.file(hookOutputUri);
          if (await hookOutputFile.exists()) {
            await hookOutputFile.delete();
          }

          final arguments = [
            '--packages=${packageLayout.packageConfigUri.toFilePath()}',
            hookKernelFile.path,
            '--config=${inputFile.toFilePath()}',
          ];
          final wrappedLogger = await createFileStreamingLogger(
            fileSystemUntraced: _fileSystemUntraced,
            logger: logger,
            buildDirUri: buildDirUri,
          );
          final workingDirectory = input.packageRoot;
          final result = await runProcess(
            filesystem: hookFileSystem,
            workingDirectory: workingDirectory,
            executable: dartExecutable,
            arguments: arguments,
            logger: wrappedLogger,
            includeParentEnvironment: false,
            environment: hookEnvironment,
            task: hookTask,
          );

          var deleteOutputIfExists = false;
          try {
            if (result.exitCode != 0) {
              final commandString = formatCommandString(
                workingDirectory: workingDirectory,
                currentDirectory: hookFileSystem.currentDirectory.uri,
                executable: dartExecutable,
                arguments: arguments,
              );
              logger.severe('''
  Running doctor for package:${input.packageName} failed.
  $_doctorScriptName returned with exit code: ${result.exitCode}.
  To reproduce run:
  $commandString
  stderr:
  ${result.stderr}
  stdout:
  ${result.stdout}
          ''');
              deleteOutputIfExists = true;
              return [
                DoctorValidationResult(
                  title: 'Doctor hook',
                  type: DoctorValidationType.crash,
                  statusInfo: 'the doctor check crashed',
                  messages: [
                    DoctorValidationMessage.error(
                      'Due to an error, the doctor check for '
                      'package:${input.packageName} did not complete '
                      '(exit code ${result.exitCode}).',
                    ),
                    if (result.stderr.trim().isNotEmpty)
                      DoctorValidationMessage.error(result.stderr.trim()),
                    if (result.stdout.trim().isNotEmpty)
                      DoctorValidationMessage(result.stdout.trim()),
                  ],
                ),
              ];
            }

            final outputResult = await readOutputJsonFromUri(
              hookOutputFile: hookOutputFile,
              packageName: input.packageName,
              logger: logger,
              failureHeader: 'Running doctor',
            );
            if (outputResult.isFailure) {
              deleteOutputIfExists = true;
              return [
                DoctorValidationResult(
                  title: 'Doctor hook',
                  type: DoctorValidationType.crash,
                  statusInfo: 'the doctor check produced invalid output',
                  messages: [
                    DoctorValidationMessage.error(
                      'The doctor hook for package:${input.packageName} '
                      'produced invalid output.',
                    ),
                  ],
                ),
              ];
            }
            final output = DoctorOutput(outputResult.success);
            final errors = await ProtocolBase.validateDoctorOutput(
              input,
              output,
            );
            if (errors.isNotEmpty) {
              printValidationErrors(
                logger,
                'doctor hook of package:${input.packageName} has invalid '
                'output',
                errors,
              );
              deleteOutputIfExists = true;
              return [
                DoctorValidationResult(
                  title: 'Doctor hook',
                  type: DoctorValidationType.crash,
                  statusInfo: 'the doctor check produced invalid output',
                  messages: [
                    DoctorValidationMessage.error(
                      'The doctor hook for package:${input.packageName} '
                      'produced invalid output.',
                    ),
                    for (final error in errors)
                      DoctorValidationMessage.error(error),
                  ],
                ),
              ];
            }
            return output.validations;
          } finally {
            if (deleteOutputIfExists) {
              if (await hookOutputFile.exists()) {
                await hookOutputFile.delete();
              }
            }
          }
        },
      ),
    );
  }
}
