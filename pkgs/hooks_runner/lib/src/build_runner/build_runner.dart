// Copyright (c) 2023, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:async';
import 'dart:convert';
import 'dart:developer';
import 'dart:io' show Platform;

import 'package:collection/collection.dart';
import 'package:file/file.dart';
import 'package:hooks/hooks.dart';
import 'package:logging/logging.dart';
import 'package:package_config/package_config.dart';
import 'package:record_use/record_use.dart';

import '../dependencies_hash_file/dependencies_hash_file.dart';
import '../locking/locking.dart';
import '../model/build_result.dart';
import '../model/hook_result.dart';
import '../model/link_result.dart';
import '../package_layout/package_layout.dart';
import '../utils/run_process.dart';
import 'build_planner.dart';
import 'failure.dart';
import 'hook_compiler.dart';
import 'hook_environment.dart' as hook_env;
import 'hook_io.dart';
import 'record_use_config.dart';
import 'result.dart';
import 'tracing_file_system.dart';
import 'user_defines.dart';

export 'hook_compiler.dart' show parseDepFileInputs;
export 'hook_environment.dart' show filteredEnvironment;
export 'user_defines.dart' show LoadedUserDefines, UserDefines;

typedef InputCreator = HookInputBuilder Function();

typedef BuildInputCreator = BuildInputBuilder Function();

typedef LinkInputCreator = LinkInputBuilder Function();

typedef _HookValidator =
    Future<ValidationErrors> Function(HookInput input, HookOutput output);

/// The programmatic API to be used by Dart launchers to invoke native builds.
///
/// These methods are invoked by launchers such as dartdev (for `dart run`)
/// and flutter_tools (for `flutter run` and `flutter build`).
///
/// The native assets build runner does not support reentrancy for identical
/// [BuildInput] and [LinkInput]! For more info see:
/// https://github.com/dart-lang/native/issues/1319
class NativeAssetsBuildRunner {
  /// The sequential parts of a build are reported on a single task.
  ///
  /// If we ever start doing concurrent hook invocations, we'll need to split
  /// it up in multiple tasks.
  final _task = TimelineTask();

  /// Traced by [_task], cannot be used for concurrent actions.
  ///
  /// Use [_fileSystemUntraced] for actions that must not be traced.
  ///
  /// This uses [_fileSystemUntraced] under the hood.
  late final TracingFileSystem _fileSystem;

  /// Not traced by [_task], can be used for concurrent actions.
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

  NativeAssetsBuildRunner({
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
           hook_env.filteredEnvironment(includeHookEnvironmentVariable) {
    if (!dartExecutable.isAbsolute) {
      throw ArgumentError.value(
        dartExecutable,
        'dartExecutable',
        'Must be an absolute path.',
      );
    }
    _fileSystem = TracingFileSystem(fileSystem, _task);
  }

  /// Checks whether any build hooks need to be run for [runPackageName].
  ///
  /// Only transitive dependencies of [runPackageName] are included (plus its
  /// direct dev dependencies when [includeDevDependencies] is `true`).
  ///
  /// This method is invoked by launchers such as dartdev (for `dart run`) and
  /// flutter_tools (for `flutter run` and `flutter build`).
  Future<List<String>> packagesWithBuildHooks({
    required String runPackageName,
    required bool includeDevDependencies,
  }) async {
    final planner = await _planner;
    final packagesWithHook = await planner.packagesWithHook(
      Hook.build,
      runPackageName: runPackageName,
      includeDevDependencies: includeDevDependencies,
    );
    return packagesWithHook.map((e) => e.name).toList();
  }

  /// Checks whether any link hooks need to be run for [runPackageName].
  ///
  /// Only transitive dependencies of [runPackageName] are included (plus its
  /// direct dev dependencies when [includeDevDependencies] is `true`).
  ///
  /// Since link hooks are invoked regardless of whether any build hook outputs
  /// assets for linking, packages may define only a `hook/link.dart` without a
  /// `hook/build.dart`.
  ///
  /// This method is invoked by launchers such as dartdev (for `dart build`) and
  /// flutter_tools (for `flutter run` and `flutter build`).
  Future<List<String>> packagesWithLinkHooks({
    required String runPackageName,
    required bool includeDevDependencies,
  }) async {
    final planner = await _planner;
    final packagesWithHook = await planner.packagesWithHook(
      Hook.link,
      runPackageName: runPackageName,
      includeDevDependencies: includeDevDependencies,
    );
    return packagesWithHook.map((e) => e.name).toList();
  }

  Future<Result<HookResult, HooksRunnerFailure>> _checkUserDefines(
    LoadedUserDefines? loadedUserDefines,
  ) async => _timeAsync('_checkUserDefines', () async {
    final check = checkUserDefines(loadedUserDefines, logger: logger);
    if (check.isFailure) {
      return check.asFailure;
    }
    return Success(
      HookResult(
        dependencies: switch (userDefines?.workspacePubspec) {
          null => [],
          final pubspec => [pubspec],
        },
      ),
    );
  });

  /// This method is invoked by launchers such as dartdev (for `dart run`) and
  /// flutter_tools (for `flutter run` and `flutter build`).
  ///
  /// The native assets build runner does not support reentrancy for identical
  /// [BuildInput] and [LinkInput]! For more info see:
  /// https://github.com/dart-lang/native/issues/1319
  ///
  /// Only transitive dependencies of [runPackageName] are built (plus its
  /// direct dev dependencies when [includeDevDependencies] is `true`).
  ///
  /// The base protocol can be extended with [extensions]. See
  /// [ProtocolExtension] for more documentation.
  ///
  /// The validations contributed by [extensions] run only on freshly produced
  /// hook output. When a cached hook result is reused, its output is not
  /// re-validated, so a validation is never re-run against a cache hit.
  ///
  /// Returns a [Future] that completes with a [Result]. On success, the
  /// [Result] is a [Success] containing the [BuildResult], which encapsulates
  /// the outputs of all successful build hook executions. On failure, the
  /// [Result] is a [Failure] containing a [HooksRunnerFailure] indicating the
  /// reason for the build failure.
  Future<Result<BuildResult, HooksRunnerFailure>> build({
    required List<ProtocolExtension> extensions,
    required bool linkingEnabled,
    required String runPackageName,
    required bool includeDevDependencies,
  }) async => _timeAsync('BuildRunner.build', () async {
    final planResult = await _makePlan(
      hook: .build,
      runPackageName: runPackageName,
      includeDevDependencies: includeDevDependencies,
    );
    if (planResult.isFailure) {
      return planResult.asFailure;
    }
    final (buildPlan, packageGraph) = planResult.success;
    if (buildPlan.isEmpty) {
      // Return eagerly if there are no build hooks at all.
      return Success(HookResult());
    }

    final loadedUserDefines = await _loadedUserDefines;
    final hookResultUserDefines = await _checkUserDefines(loadedUserDefines);
    if (hookResultUserDefines.isFailure) {
      return hookResultUserDefines;
    }
    var hookResult = hookResultUserDefines.success;

    // Give every extension the runner's logger before any other method is
    // invoked on it.
    for (final e in extensions) {
      e.setupLogger(logger);
    }

    /// Key is packageName.
    final globalAssetsForBuild = <String, List<EncodedAsset>>{};
    for (final package in buildPlan) {
      final dependencies = packageGraph.neighborsOf(package.name).toSet();
      final assetsForBuild = <String, List<EncodedAsset>>{
        for (final entry in globalAssetsForBuild.entries)
          if (dependencies.contains(entry.key)) entry.key: entry.value,
      };

      final inputBuilder = BuildInputBuilder();

      for (final e in extensions) {
        e.setupBuildInput(inputBuilder);
      }
      inputBuilder.config.setupBuild(linkingEnabled: linkingEnabled);
      inputBuilder.setupBuildInput(assets: assetsForBuild);

      final (buildDirUri, outDirUri, outDirSharedUri) = await _setupDirectories(
        Hook.build,
        inputBuilder,
        package,
      );

      inputBuilder.setupShared(
        packageName: package.name,
        packageRoot: packageLayout.packageRoot(package.name),
        outputFile: buildDirUri.resolve('output.json'),
        outputDirectoryShared: outDirSharedUri,
        userDefines: loadedUserDefines?[package.name],
      );

      final input = inputBuilder.build();
      final errors = [
        ...await ProtocolBase.validateBuildInput(input),
        for (final e in extensions) ...await e.validateBuildInput(input),
      ];
      if (errors.isNotEmpty) {
        _printErrors('Build input for ${package.name} contains errors', errors);
        return const Failure(HooksRunnerFailure.internal);
      }

      final result = await _runHookForPackageCached(
        Hook.build,
        input,
        (input, output) async => [
          for (final e in extensions)
            ...await e.validateBuildOutput(
              input as BuildInput,
              output as BuildOutput,
            ),
          ...await _validateAssetsForLinking(
            output as BuildOutput,
            packageGraph,
          ),
        ],
        null,
        buildDirUri,
        outDirUri,
        extensions: extensions,
      );
      if (result.isFailure) {
        return result.asFailure;
      }
      final (hookOutput, hookDeps) = result.success;
      hookResult = hookResult.copyAdd(hookOutput, hookDeps);
      globalAssetsForBuild[package.name] =
          (hookOutput as BuildOutput).assets.encodedAssetsForBuild;
    }

    // We only perform application wide validation in the final result of
    // building all assets (i.e. in the build step if linking is not enabled or
    // in the link step if linking is enableD).
    if (linkingEnabled) return Success(hookResult);

    final errors = [
      for (final e in extensions)
        ...await e.validateApplicationAssets(hookResult.encodedAssets),
    ];
    if (errors.isEmpty) return Success(hookResult);

    _printErrors('Application asset verification failed', errors);
    return const Failure(HooksRunnerFailure.hookRun);
  });

  /// This method is invoked by launchers such as dartdev (for `dart run`) and
  /// flutter_tools (for `flutter run` and `flutter build`).
  ///
  /// The native assets build runner does not support reentrancy for identical
  /// [BuildInput] and [LinkInput]! For more info see:
  /// https://github.com/dart-lang/native/issues/1319
  ///
  /// Only transitive dependencies of [runPackageName] are linked (plus its
  /// direct dev dependencies when [includeDevDependencies] is `true`).
  ///
  /// The base protocol can be extended with [extensions]. See
  /// [ProtocolExtension] for more documentation.
  ///
  /// The validations contributed by [extensions] run only on freshly produced
  /// hook output. When a cached hook result is reused, its output is not
  /// re-validated, so a validation is never re-run against a cache hit.
  ///
  /// Returns a [Future] that completes with a [Result]. On success, the
  /// [Result] is a [Success] containing the [LinkResult], which encapsulates
  /// the outputs of all successful link hook executions. On failure, the
  /// [Result] is a [Failure] containing a [HooksRunnerFailure] indicating the
  /// reason for the failure.
  Future<Result<LinkResult, HooksRunnerFailure>> link({
    required List<ProtocolExtension> extensions,
    @Deprecated('Use recordUse instead') Uri? resourceIdentifiers,
    RecordUseConfig? recordUse,
    required BuildResult buildResult,
    required String runPackageName,
    required bool includeDevDependencies,
  }) async => _timeAsync('BuildRunner.link', () async {
    final planResult = await _makePlan(
      hook: .link,
      runPackageName: runPackageName,
      includeDevDependencies: includeDevDependencies,
    );
    if (planResult.isFailure) return planResult.asFailure;
    final (buildPlan, packageGraph) = planResult.success;
    if (buildPlan.isEmpty) {
      // Return eagerly if there are no link hooks at all.
      return Success(HookResult());
    }

    final loadedUserDefines = await _loadedUserDefines;
    final hookResultUserDefines = await _checkUserDefines(loadedUserDefines);
    if (hookResultUserDefines.isFailure) {
      return hookResultUserDefines;
    }
    var linkResult = hookResultUserDefines.success;

    // Give every extension the runner's logger before any other method is
    // invoked on it.
    for (final e in extensions) {
      e.setupLogger(logger);
    }

    Recordings? packageRecordings;
    final targetRecordingsFile = recordUse?.file ?? resourceIdentifiers;
    if (targetRecordingsFile != null) {
      final file = _fileSystem.file(targetRecordingsFile);
      try {
        final content = await file.readAsString();
        packageRecordings = Recordings.fromJson(
          jsonDecode(content) as Map<String, Object?>,
        );
      } on FormatException catch (e) {
        logger.severe(
          'Failed to parse resource identifiers from $targetRecordingsFile: $e',
        );
        return const Failure(HooksRunnerFailure.internal);
      }
    }

    /// The key is the package name of the destination package.
    final globalAssetsForLink = <String, Map<String, List<EncodedAsset>>>{};
    for (final package in buildPlan) {
      final dependencies = {
        ...packageGraph.inverseNeighborsOf(package.name),
        package.name,
      };

      final assetsFromLinking = (globalAssetsForLink[package.name] ?? {})
          .entries
          .where((entry) => dependencies.contains(entry.key))
          .expand((e) => e.value)
          .toList();

      final inputBuilder = LinkInputBuilder();
      for (final e in extensions) {
        e.setupLinkInput(inputBuilder);
      }
      inputBuilder.config.setupHooksRunner(recordUse: recordUse);

      final (buildDirUri, outDirUri, outDirSharedUri) = await _setupDirectories(
        Hook.link,
        inputBuilder,
        package,
      );

      final recordedUsesFile = packageRecordings != null
          ? buildDirUri.resolve('recorded_uses.json')
          : null;

      inputBuilder.setupShared(
        packageName: package.name,
        packageRoot: packageLayout.packageRoot(package.name),
        outputFile: buildDirUri.resolve('output.json'),
        outputDirectoryShared: outDirSharedUri,
        userDefines: loadedUserDefines?[package.name],
      );

      inputBuilder.setupLink(
        assets: buildResult.encodedAssetsForLinking[package.name] ?? [],
        recordedUsesFile: recordedUsesFile,
        assetsFromLinking: assetsFromLinking,
      );

      final input = inputBuilder.build();
      final errors = [
        ...await ProtocolBase.validateLinkInput(input),
        for (final e in extensions) ...await e.validateLinkInput(input),
      ];
      if (errors.isNotEmpty) {
        _printErrors('Link input for ${package.name} contains errors', errors);
        return const Failure(HooksRunnerFailure.internal);
      }

      final result = await _runHookForPackageCached(
        Hook.link,
        input,
        (input, output) async => [
          for (final e in extensions)
            ...await e.validateLinkOutput(
              input as LinkInput,
              output as LinkOutput,
            ),
        ],
        packageRecordings,
        buildDirUri,
        outDirUri,
        extensions: extensions,
      );
      if (result.isFailure) {
        return result.asFailure;
      }
      final (hookOutput, hookDeps) = result.success;
      linkResult = linkResult.copyAdd(hookOutput, hookDeps);

      // Merge the assets into the global asset map.
      (hookOutput as LinkOutput).assets.encodedAssetsForLink.forEach(
        (packageName, assetsForPackage) => globalAssetsForLink.update(
          packageName,
          (current) => {
            ...current,
            ...{package.name: assetsForPackage},
          },
          ifAbsent: () => {package.name: assetsForPackage},
        ),
      );
    }

    final errors = [
      for (final e in extensions)
        ...await e.validateApplicationAssets([
          ...buildResult.encodedAssets,
          ...linkResult.encodedAssets,
        ]),
    ];
    if (errors.isEmpty) return Success(linkResult);

    _printErrors('Application asset verification failed', errors);
    return const Failure(HooksRunnerFailure.hookRun);
  });

  void _printErrors(String message, ValidationErrors errors) =>
      printValidationErrors(logger, message, errors);

  Future<(Uri, Uri, Uri)> _setupDirectories(
    Hook hook,
    HookInputBuilder inputBuilder,
    Package package,
  ) => _timeAsync('_setupDirectories', () async {
    final buildDirName = inputBuilder.computeChecksum();
    final packageName = package.name;
    final buildDirUri = packageLayout.dartToolHooksRunner.resolve(
      '$packageName/$buildDirName/',
    );
    final outDirUri = buildDirUri.resolve('out/');
    final outDir = _fileSystem.directory(outDirUri);
    if (!await outDir.exists()) {
      // TODO(https://dartbug.com/50565): Purge old or unused folders.
      await outDir.create(recursive: true);
    }
    final outDirSharedUri = packageLayout.dartToolHooksRunner.resolve(
      'shared/${package.name}/${hook.name}/',
    );
    final outDirShared = _fileSystem.directory(outDirSharedUri);
    if (!await outDirShared.exists()) {
      // TODO(https://dartbug.com/50565): Purge old or unused folders.
      await outDirShared.create(recursive: true);
    }
    return (buildDirUri, outDirUri, outDirSharedUri);
  });

  Future<Result<(HookOutput, List<Uri>), HooksRunnerFailure>>
  _runHookForPackageCached(
    Hook hook,
    HookInput input,
    _HookValidator validator,
    Recordings? packageRecordings,
    Uri buildDirUri,
    Uri outputDirectory, {
    required List<ProtocolExtension> extensions,
  }) async => _timeAsync(
    '_runHookForPackageCached',
    arguments: {'hook': hook.name, 'package': input.packageName},
    () async {
      try {
        return await runUnderDirectoriesLock(
          _fileSystem,
          [
            _fileSystem.directory(input.outputDirectoryShared).parent.uri,
            _fileSystem.directory(outputDirectory).parent.uri,
          ],
          timeout: singleHookTimeout,
          logger: logger,
          () async {
            final hookCompileResult = await _compileHookForPackageCached(
              input.packageName,
              buildDirUri,
              input.packageRoot.resolve('hook/${hook.scriptName}'),
            );
            if (hookCompileResult.isFailure) return hookCompileResult.asFailure;
            final (hookKernelFile, hookHashes, didRecompile) =
                hookCompileResult.success;

            Uri? resources;
            if (packageRecordings != null) {
              final resourcesFile = _fileSystem.file(
                buildDirUri.resolve('recorded_uses.json'),
              );
              resources = resourcesFile.uri;
              await resourcesFile.create();
              final filteredRecordings = packageRecordings.filter(
                definitionPackageName: input.packageName,
              );
              await resourcesFile.writeAsString(
                hookJsonEncoder.convert(filteredRecordings.toJson()),
              );
            }

            final inputFile = _fileSystem.file(
              buildDirUri.resolve('input.json'),
            );
            final outputFile = _fileSystem.file(input.outputFile);

            final dependenciesHashFile = buildDirUri.resolve(
              'dependencies.dependencies_hash_file.json',
            );
            final dependenciesHashes = DependenciesHashFile(
              _fileSystem,
              fileUri: dependenciesHashFile,
              task: _task,
            );
            final lastModifiedCutoffTime = DateTime.now();
            if (await inputFile.exists() &&
                await outputFile.exists() &&
                await dependenciesHashes.exists()) {
              final String? outdatedDependencyString;
              if (didRecompile) {
                // Note, we can only rely on didRecompile as long as the hook
                // compilations are not shared across different `BuildConfig`s.
                // Once we start sharing compilations across different
                // `BuildConfig`s, we'll need to actually hash the dill file
                // (slow because it's big) or the dart sources.

                // At least one of the Dart sources of the hook changed, rerun
                // it.
                outdatedDependencyString =
                    'Hook Dart sources and ${hookKernelFile.path}';
              } else {
                final inputResult = await _readHookInputFromUri(
                  hook,
                  inputFile,
                  input.packageName,
                );
                if (inputResult.isFailure) {
                  return const Failure(HooksRunnerFailure.hookRun);
                }
                final inputOld = inputResult.success;
                if (!const DeepCollectionEquality().equals(
                  inputOld.json,
                  input.json,
                )) {
                  outdatedDependencyString = 'Input changed';
                } else {
                  final outputResult = await _readHookOutputFromUri(
                    hook,
                    outputFile,
                    input.packageName,
                  );
                  if (outputResult.isFailure) {
                    return const Failure(HooksRunnerFailure.hookRun);
                  }
                  final output = outputResult.success;

                  final outdatedDependency = await dependenciesHashes
                      .findOutdatedDependency(hookEnvironment);
                  if (outdatedDependency != null) {
                    // At least one of the build output dependencies changed,
                    // rerun the hook.
                    outdatedDependencyString = outdatedDependency;
                  } else {
                    logger.info(
                      'Skipping ${hook.name} for ${input.packageName}'
                      ' in ${buildDirUri.toFilePath()}.'
                      ' Last build on ${output.timestamp}.',
                    );
                    return Success((
                      output,
                      [...hookHashes.fileSystemEntities, ?resources],
                    ));
                  }
                }
              }
              logger.info(
                'Rerunning ${hook.name} for ${input.packageName}'
                ' in ${buildDirUri.toFilePath()}. '
                '$outdatedDependencyString',
              );
            }

            final result = await _runHookForPackage(
              hook,
              input,
              validator,
              resources,
              hookKernelFile,
              hookEnvironment,
              buildDirUri,
              outputDirectory,
            );
            if (result.isFailure) {
              if (await dependenciesHashes.exists()) {
                await dependenciesHashes.delete();
              }
              return result.asFailure;
            } else {
              final success = result.success;
              final modifiedDuringBuild = await dependenciesHashes.updateHashes(
                [...success.dependencies, ?resources],
                lastModifiedCutoffTime,
                hookEnvironment,
                outputFiles: _assetFiles(success, extensions),
              );
              if (modifiedDuringBuild != null) {
                logger.severe(
                  'File modified during build. Build must be rerun.',
                );
              }
              return Success((
                success,
                [...hookHashes.fileSystemEntities, ?resources],
              ));
            }
          },
        );
      } on TimeoutException catch (e) {
        logger.severe(
          'Building assets for package:${input.packageName} failed.\n$e',
        );
        return const Failure(HooksRunnerFailure.infra);
      } on FileSystemException catch (e) {
        logger.severe(
          'Building assets for package:${input.packageName} failed.\n$e',
        );
        return const Failure(HooksRunnerFailure.infra);
      }
    },
  );

  /// Determines whether to allow an environment variable through
  /// if [hookEnvironment] is not passed in.
  ///
  /// This allows environment variables needed to run mainstream compilers.
  static bool includeHookEnvironmentVariable(String environmentVariableName) =>
      hook_env.includeHookEnvironmentVariable(environmentVariableName);

  Future<Result<HookOutput, HooksRunnerFailure>> _runHookForPackage(
    Hook hook,
    HookInput input,
    _HookValidator validator,
    Uri? resources,
    File hookKernelFile,
    Map<String, String> environment,
    Uri buildDirUri,
    Uri outputDirectory,
  ) => _timeAsync('_runHookForPackage', () async {
    final inputFile = buildDirUri.resolve('input.json');
    final inputFileContents = hookJsonEncoder.convert(input.json);
    logger.info('input.json contents:\n$inputFileContents');
    await _fileSystem.file(inputFile).writeAsString(inputFileContents);
    final hookOutputUri = input.outputFile;
    final hookOutputFile = _fileSystem.file(hookOutputUri);
    if (await hookOutputFile.exists()) {
      // Ensure we'll never read outdated build results.
      await hookOutputFile.delete();
    }

    final arguments = [
      '--packages=${packageLayout.packageConfigUri.toFilePath()}',
      hookKernelFile.path,
      '--config=${inputFile.toFilePath()}',
      if (resources != null) resources.toFilePath(),
    ];
    final wrappedLogger = await _createFileStreamingLogger(buildDirUri);
    final workingDirectory = input.packageRoot;
    final result = await runProcess(
      filesystem: _fileSystem,
      workingDirectory: workingDirectory,
      executable: dartExecutable,
      arguments: arguments,
      logger: wrappedLogger,
      includeParentEnvironment: false,
      environment: environment,
      task: _task,
    );

    var deleteOutputIfExists = false;
    try {
      if (result.exitCode != 0) {
        final printWorkingDir =
            workingDirectory != _fileSystem.currentDirectory.uri;
        final commandString = [
          if (printWorkingDir) '(cd ${workingDirectory.toFilePath()};',
          dartExecutable.toFilePath(),
          ...arguments.map((a) => a.contains(' ') ? "'$a'" : a),
          if (printWorkingDir) ')',
        ].join(' ');
        logger.severe('''
  Building assets for package:${input.packageName} failed.
  ${hook.scriptName} returned with exit code: ${result.exitCode}.
  To reproduce run:
  $commandString
  stderr:
  ${result.stderr}
  stdout:
  ${result.stdout}
          ''');
        deleteOutputIfExists = true;
        if (result.exitCode > 2 && result.exitCode < 255) {
          logger.warning(
            'Hook exited with a reserved exit code: ${result.exitCode}. '
            'Only 0, 1, 2, and 255 are in use.',
          );
        }
        final failureType = switch (result.exitCode) {
          2 => HooksRunnerFailure.infra,
          _ => HooksRunnerFailure.hookRun,
        };
        return Failure(failureType);
      }

      final outputResult = await _readHookOutputFromUri(
        hook,
        hookOutputFile,
        input.packageName,
      );
      if (outputResult.isFailure) {
        return outputResult.asFailure;
      }
      final output = outputResult.success;
      final errors = await _validate(input, output, validator);
      if (errors.isNotEmpty) {
        _printErrors(
          '$hook hook of package:${input.packageName} has invalid output',
          errors,
        );
        deleteOutputIfExists = true;
        return const Failure(HooksRunnerFailure.hookRun);
      }
      return Success(output);
    } finally {
      if (deleteOutputIfExists) {
        if (await hookOutputFile.exists()) {
          await hookOutputFile.delete();
        }
      }
    }
  });

  Future<Logger> _createFileStreamingLogger(Uri buildDirUri) =>
      createFileStreamingLogger(
        fileSystemUntraced: _fileSystemUntraced,
        logger: logger,
        buildDirUri: buildDirUri,
      );

  Future<
    Result<
      (File kernelFile, DependenciesHashFile cacheFile, bool didCompile),
      HooksRunnerFailure
    >
  >
  _compileHookForPackageCached(
    String packageName,
    Uri buildDirUri,
    Uri scriptUri,
  ) => _compiler.compileHookForPackageCached(
    fileSystem: _fileSystem,
    packageName: packageName,
    buildDirUri: buildDirUri,
    scriptUri: scriptUri,
    task: _task,
  );

  Future<ValidationErrors> _validate(
    HookInput input,
    HookOutput output,
    _HookValidator validator,
  ) async {
    final errors = input is BuildInput
        ? await ProtocolBase.validateBuildOutput(input, output as BuildOutput)
        : await ProtocolBase.validateLinkOutput(
            input as LinkInput,
            output as LinkOutput,
          );
    errors.addAll(await validator(input, output));
    return errors;
  }

  Future<ValidationErrors> _validateAssetsForLinking(
    BuildOutput output,
    PackageGraph dependencyGraph,
  ) async {
    if (output.assets.encodedAssetsForLinking.isEmpty) return const [];
    final planner = await _planner;
    final errors = <String>[];
    for (final MapEntry(key: targetPackage, value: assets)
        in output.assets.encodedAssetsForLinking.entries) {
      if (!dependencyGraph.map.containsKey(targetPackage) ||
          !await planner.hasHook(targetPackage, .link)) {
        for (final asset in assets) {
          errors.add(
            'Asset "$asset" is sent to package "$targetPackage" for'
            ' linking, but that package does not have a link hook.',
          );
        }
      }
    }
    return errors;
  }

  late final Future<NativeAssetsBuildPlanner> _planner =
      NativeAssetsBuildPlanner.fromPackageConfigUri(
        packageConfigUri: packageLayout.packageConfigUri,
        dartExecutable: Uri.file(Platform.resolvedExecutable),
        logger: logger,
        packageLayout: packageLayout,
        fileSystem: _fileSystem,
        task: _task,
      );

  Future<
    Result<(BuildPlan plan, PackageGraph dependencyGraph), HooksRunnerFailure>
  >
  _makePlan({
    required Hook hook,
    required String runPackageName,
    required bool includeDevDependencies,
  }) async => _timeAsync('_makePlan', () async {
    final planner = await _planner;
    return switch (hook) {
      .build => await planner.makeBuildHookPlan(
        runPackageName: runPackageName,
        includeDevDependencies: includeDevDependencies,
      ),
      .link => await planner.makeLinkHookPlan(
        runPackageName: runPackageName,
        includeDevDependencies: includeDevDependencies,
      ),
    };
  });

  Future<Result<HookInput, HooksRunnerFailure>> _readHookInputFromUri(
    Hook hook,
    File hookInputFile,
    String packageName,
  ) async {
    final file = hookInputFile;
    final fileContents = await file.readAsString();
    logger.info('input.json contents:\n$fileContents');
    final Map<String, Object?> hookInputJson;
    try {
      hookInputJson = jsonDecode(fileContents) as Map<String, Object?>;
    } on FormatException catch (e) {
      logger.severe('''
Building assets for package:$packageName failed.
${hookInputFile.uri.toFilePath()} contained a format error.

Contents: $fileContents.
${e.message}''');
      return const Failure(HooksRunnerFailure.hookRun);
    }
    switch (hook) {
      case .build:
        final buildInput = BuildInput(hookInputJson);
        return Success(buildInput);
      case .link:
        final linkInput = LinkInput(hookInputJson);
        return Success(linkInput);
    }
  }

  Future<Result<HookOutput, HooksRunnerFailure>> _readHookOutputFromUri(
    Hook hook,
    File hookOutputFile,
    String packageName,
  ) async {
    final jsonResult = await readOutputJsonFromUri(
      hookOutputFile: hookOutputFile,
      packageName: packageName,
      logger: logger,
    );
    if (jsonResult.isFailure) return jsonResult.asFailure;
    final hookOutputJson = jsonResult.success;
    switch (hook) {
      case .build:
        final output = BuildOutputMaybeFailure(hookOutputJson);
        switch (output) {
          case BuildOutput _:
            return Success(output);
          case BuildOutputFailure(type: FailureType.infra):
            return const Failure(HooksRunnerFailure.infra);
          case BuildOutputFailure _:
            return const Failure(HooksRunnerFailure.hookRun);
        }
      case .link:
        final output = LinkOutputMaybeFailure(hookOutputJson);
        switch (output) {
          case LinkOutput _:
            return Success(output);
          case LinkOutputFailure(type: FailureType.infra):
            return const Failure(HooksRunnerFailure.infra);
          case LinkOutputFailure _:
            return const Failure(HooksRunnerFailure.hookRun);
        }
    }
  }

  late final Future<LoadedUserDefines?> _loadedUserDefines = loadUserDefines(
    fileSystem: _fileSystem,
    userDefines: userDefines,
    task: _task,
  );

  Future<T> _timeAsync<T>(
    String name,
    Future<T> Function() function, {
    Map<String, Object>? arguments,
  }) => timeAsync(_task, name, function, arguments: arguments);
}

Iterable<EncodedAsset> _allEncodedAssets(HookOutput output) {
  if (output is BuildOutput) {
    return [
      ...output.assets.encodedAssets,
      ...output.assets.encodedAssetsForBuild,
      ...output.assets.encodedAssetsForLinking.values.expand((e) => e),
    ];
  } else if (output is LinkOutput) {
    return [
      ...output.assets.encodedAssets,
      ...output.assets.encodedAssetsForLink.values.expand((e) => e),
    ];
  }
  return [];
}

List<Uri> _assetFiles(HookOutput output, List<ProtocolExtension> extensions) {
  final allAssets = _allEncodedAssets(output).toList();
  return [
    for (final ext in extensions) ...ext.outputFiles(allAssets),
  ];
}
