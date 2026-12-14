// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:async';
import 'dart:developer';
import 'dart:io' show Platform;
import 'dart:math' show max, min;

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
///   dependencies are allowed and hooks run concurrently (bounded by
///   [maxConcurrency]).
/// * Compilation (`hook.dill`) is cached, while hook execution is never cached
///   so diagnostics always inspect the live host environment.
/// * Individual hook failures (compile error, non-zero exit code, malformed or
///   invalid output, timeout, or file system error) are reported as
///   [PackageDoctorCrash] entries rather than aborting other packages' checks.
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

  /// Timeout applied separately to each phase of a doctor hook invocation:
  /// running `hook/doctor.dart`, compiling `hook/doctor.dart` to kernel, and
  /// acquiring the per-package directory lock.
  ///
  /// Compiling the hook and waiting for the directory lock are runner overhead
  /// and receive their own timeouts rather than consuming the hook's execution
  /// budget (currently sharing this parameter). Defaults to 60 seconds.
  final Duration singleHookTimeout;

  /// Maximum number of doctor hooks compiled and executed concurrently.
  ///
  /// Defaults to [Platform.numberOfProcessors].
  final int maxConcurrency;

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

  late final Future<PackageGraph> _packageGraph =
      PackageGraph.loadFromPackageConfigUri(
        fileSystem: _fileSystem,
        packageConfigUri: packageLayout.packageConfigUri,
      );

  final _hasHookCache = <(String, String), bool>{};

  Future<List<Package>> _loadPackagesWithDoctorHooks({
    required bool includeDevDependencies,
  }) => timeAsync(
    _task,
    'DoctorHookRunner.packagesWithDoctorHooks',
    () async {
      final workspaceGraph = await _packageGraph;
      final packageGraph = workspaceGraph.roots.isNotEmpty
          ? workspaceGraph.subGraphFromRoots(
              workspaceGraph.roots,
              includeDevDependencies: includeDevDependencies,
            )
          : workspaceGraph;
      return findPackagesWithHookScript(
        packageLayout: packageLayout,
        packageGraph: packageGraph,
        fileSystem: _fileSystem,
        logger: logger,
        scriptName: _doctorScriptName,
        cache: _hasHookCache,
      );
    },
  );

  DoctorHookRunner({
    required this.logger,
    required this.dartExecutable,
    required FileSystem fileSystem,
    required this.packageLayout,
    Duration? singleHookTimeout,
    int? maxConcurrency,
    Map<String, String>? hookEnvironment,
    this.userDefines,
  }) : _fileSystemUntraced = fileSystem,
       singleHookTimeout = singleHookTimeout ?? const Duration(seconds: 60),
       maxConcurrency = maxConcurrency ?? max(1, Platform.numberOfProcessors),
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
    if (this.maxConcurrency < 1) {
      throw ArgumentError.value(
        this.maxConcurrency,
        'maxConcurrency',
        'Must be at least 1.',
      );
    }
    _fileSystem = TracingFileSystem(fileSystem, _task);
  }

  /// Checks which packages in the dependency graph have `hook/doctor.dart`
  /// hooks, sorted alphabetically by package name.
  Future<List<String>> packagesWithDoctorHooks({
    bool includeDevDependencies = true,
  }) async {
    final packages = await _loadPackagesWithDoctorHooks(
      includeDevDependencies: includeDevDependencies,
    );
    return [for (final package in packages) package.name];
  }

  /// Runs `hook/doctor.dart` hooks across all discovered packages concurrently.
  ///
  /// The returned [DoctorResult.packageResults] are sorted alphabetically by
  /// [PackageDoctorResult.packageName], while each package's validations and
  /// messages preserve the order emitted by the hook.
  Future<Result<DoctorResult, HooksRunnerFailure>> run({
    List<DoctorProtocolExtension> extensions = const [],
    bool includeDevDependencies = true,
  }) async => timeAsync(_task, 'DoctorHookRunner.run', () async {
    final packages = await _loadPackagesWithDoctorHooks(
      includeDevDependencies: includeDevDependencies,
    );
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

    final retainingInfo = (await _packageGraph).retainingInfoFromRoots(
      includeDevDependencies: includeDevDependencies,
    );

    final packageResults = List<PackageDoctorResult?>.filled(
      preparedHooks.length,
      null,
    );
    var nextIndex = 0;
    final workerCount = min(maxConcurrency, preparedHooks.length);
    await Future.wait([
      for (var w = 0; w < workerCount; w++)
        () async {
          while (nextIndex < preparedHooks.length) {
            final index = nextIndex++;
            final (input, buildDirUri) = preparedHooks[index];
            packageResults[index] = await _runDoctorHookForPackage(
              input,
              buildDirUri,
              retainingInfo: retainingInfo[input.packageName],
            );
          }
        }(),
    ]);

    return Success(
      DoctorResult(packageResults: packageResults.cast<PackageDoctorResult>()),
    );
  });

  Future<PackageDoctorResult> _runDoctorHookForPackage(
    DoctorInput input,
    Uri buildDirUri, {
    required RetainingInfo? retainingInfo,
  }) {
    final hookTask = TimelineTask(parent: _task);
    final hookFileSystem = TracingFileSystem(_fileSystemUntraced, hookTask);
    return timeAsync(
      hookTask,
      '_runDoctorHookForPackage',
      arguments: {'package': input.packageName},
      () async {
        final stopwatch = Stopwatch()..start();
        final dependencyPath = retainingInfo?.dependencyPath ?? const [];
        final isDevDependency = retainingInfo?.isDevDependency ?? false;
        final retainingRoots = retainingInfo?.retainingRoots ?? const [];

        PackageDoctorSuccess success(
          List<DoctorValidationResult> validations,
        ) => PackageDoctorSuccess(
          packageName: input.packageName,
          validations: validations,
          duration: (stopwatch..stop()).elapsed,
          dependencyPath: dependencyPath,
          isDevDependency: isDevDependency,
          retainingRoots: retainingRoots,
        );

        PackageDoctorCrash crash({
          required DoctorHookCrashReason reason,
          required String statusInfo,
          required List<DoctorValidationMessage> messages,
        }) => PackageDoctorCrash(
          packageName: input.packageName,
          duration: (stopwatch..stop()).elapsed,
          reason: reason,
          statusInfo: statusInfo,
          messages: messages,
          dependencyPath: dependencyPath,
          isDevDependency: isDevDependency,
          retainingRoots: retainingRoots,
        );

        var phase = 'waiting for the directory lock';
        try {
          final buildDir = hookFileSystem.directory(buildDirUri);
          if (!await buildDir.exists()) {
            await buildDir.create(recursive: true);
          }
          return await runUnderDirectoriesLock(
            hookFileSystem,
            [buildDirUri],
            timeout: singleHookTimeout,
            logger: logger,
            () async {
              phase = 'compiling hook/$_doctorScriptName';
              final hookCompileResult = await _compiler
                  .compileHookForPackageCached(
                    fileSystem: hookFileSystem,
                    packageName: input.packageName,
                    buildDirUri: buildDirUri,
                    scriptUri: input.packageRoot.resolve(
                      'hook/$_doctorScriptName',
                    ),
                    task: hookTask,
                    failureHeader: 'Running doctor',
                    timeout: singleHookTimeout,
                  );
              if (hookCompileResult.isFailure) {
                return crash(
                  reason: .compileFailed,
                  statusInfo: 'hook/doctor.dart failed to compile',
                  messages: [
                    DoctorValidationMessage.error(
                      'Compiling hook/doctor.dart for '
                      'package:${input.packageName} failed.',
                    ),
                  ],
                );
              }
              final (hookKernelFile, _, _) = hookCompileResult.success;

              final inputFile = buildDirUri.resolve('input.json');
              final inputFileContents = hookJsonEncoder.convert(input.json);
              logger.info('input.json contents:\n$inputFileContents');
              await hookFileSystem
                  .file(inputFile)
                  .writeAsString(inputFileContents);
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
              phase = 'running hook/$_doctorScriptName';
              final workingDirectory = input.packageRoot;
              var deleteOutputIfExists = false;
              try {
                final RunProcessResult result;
                try {
                  result = await withFileStreamingLogger(
                    fileSystemUntraced: _fileSystemUntraced,
                    logger: logger,
                    buildDirUri: buildDirUri,
                    action: (wrappedLogger) => runProcess(
                      filesystem: hookFileSystem,
                      workingDirectory: workingDirectory,
                      executable: dartExecutable,
                      arguments: arguments,
                      logger: wrappedLogger,
                      includeParentEnvironment: false,
                      environment: hookEnvironment,
                      timeout: singleHookTimeout,
                      task: hookTask,
                    ),
                  );
                } on TimeoutException {
                  deleteOutputIfExists = true;
                  rethrow;
                }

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
                  return crash(
                    reason: .nonZeroExit,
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
                  );
                }

                final outputResult = await readOutputJsonFromUri(
                  hookOutputFile: hookOutputFile,
                  packageName: input.packageName,
                  logger: logger,
                  failureHeader: 'Running doctor',
                );
                if (outputResult.isFailure) {
                  deleteOutputIfExists = true;
                  return crash(
                    reason: .invalidOutput,
                    statusInfo: 'the doctor check produced invalid output',
                    messages: [
                      DoctorValidationMessage.error(
                        'The doctor hook for package:${input.packageName} '
                        'produced invalid output.',
                      ),
                    ],
                  );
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
                  return crash(
                    reason: .invalidOutput,
                    statusInfo: 'the doctor check produced invalid output',
                    messages: [
                      DoctorValidationMessage.error(
                        'The doctor hook for package:${input.packageName} '
                        'produced invalid output.',
                      ),
                      for (final error in errors)
                        DoctorValidationMessage.error(error),
                    ],
                  );
                }
                return success(output.validations);
              } finally {
                if (deleteOutputIfExists) {
                  try {
                    if (await hookOutputFile.exists()) {
                      await hookOutputFile.delete();
                    }
                  } on FileSystemException catch (e) {
                    logger.warning(
                      'Failed to delete doctor output file '
                      '${hookOutputFile.path}: $e',
                    );
                  }
                }
              }
            },
          );
        } on TimeoutException catch (e) {
          logger.severe(
            'Running doctor for package:${input.packageName} timed out.\n$e',
          );
          final formattedTimeout =
              singleHookTimeout.inSeconds >= 1 &&
                  singleHookTimeout.inMilliseconds % 1000 == 0
              ? '${singleHookTimeout.inSeconds}s'
              : '${singleHookTimeout.inMilliseconds}ms';
          return crash(
            reason: .timeout,
            statusInfo: 'the doctor check timed out',
            messages: [
              DoctorValidationMessage.error(
                'The doctor check for package:${input.packageName} timed out '
                'after $formattedTimeout while $phase.',
              ),
            ],
          );
        } on FileSystemException catch (e) {
          logger.severe(
            'Running doctor for package:${input.packageName} failed.\n$e',
          );
          return crash(
            reason: .fileSystemError,
            statusInfo: 'the doctor check crashed',
            messages: [
              DoctorValidationMessage.error(
                'Due to a file system error, the doctor check for '
                'package:${input.packageName} did not complete: $e',
              ),
            ],
          );
        }
      },
    );
  }
}
