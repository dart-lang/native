// Copyright (c) 2025, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:args/args.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import 'check_licenses.dart' show isIgnoredPath;

void main(List<String> arguments) async {
  final parser = makeArgParser();

  final argResults = parser.parse(arguments);

  final workspace = loadWorkspace();

  if (argResults['help'] as bool) {
    print('A command-line tool for running CI checks on the CI or locally.');
    print('');
    print('Applies to the following packages:');
    for (final package in workspace.packages) {
      print('  - ${package.path}');
    }
    print('');
    print('Usage:');
    print(parser.usage);
    return;
  }

  final tasksToRun = tasks.where((task) => task.shouldRun(argResults)).toList();
  if (tasksToRun.isEmpty) {
    print('No tasks specified. Please specify at least one task to run.');
    exit(1);
  }

  for (final task in tasksToRun) {
    await task.run(workspace: workspace, argResults: argResults);
  }
}

ArgParser makeArgParser() {
  final parser = ArgParser()
    ..addFlag(
      'help',
      abbr: 'h',
      negatable: false,
      help: 'Prints this help message.',
    )
    ..addFlag(
      'all',
      negatable: false,
      help: 'Enable all tasks. Overridden by --no-<task> flags.',
    )
    ..addFlag(
      'fast',
      negatable: false,
      help: 'Skip slow integration tests and apitool.',
    )
    ..addFlag(
      'fix',
      negatable: false,
      help:
          'Apply auto-fixes (e.g., dart fix, dart format) instead of just '
          'checking.',
    )
    ..addFlag(
      'flutter',
      defaultsTo: true,
      help:
          'Run Flutter tasks and use Flutter SDK commands when Flutter '
          'packages are present. Pass --no-pub if using --no-flutter in a '
          'workspace that requires the Flutter SDK.',
    );
  for (final task in tasks) {
    parser.addFlag(task.name, help: task.helpMessage);
  }
  return parser;
}

/// Metadata for a package in the repository.
class WorkspacePackage {
  final String path;

  /// Whether resolving this package's dependencies requires the Flutter SDK
  /// (declares `environment.flutter` or depends on `sdk: flutter`).
  final bool requiresFlutterSdk;

  /// Whether analyzing or testing this package requires the Flutter runtime
  /// (depends on `sdk: flutter` in `dependencies` or `dev_dependencies`).
  final bool usesFlutterRuntime;

  const WorkspacePackage({
    required this.path,
    required this.requiresFlutterSdk,
    required this.usesFlutterRuntime,
  });

  bool get isTopLevel =>
      !path.contains('test_data') &&
      !path.contains('example') &&
      !path.contains('test_runner');
}

/// All packages configured in the root pub workspace.
class Workspace {
  final List<WorkspacePackage> allPackages;
  final List<WorkspacePackage> packages;
  final bool rootRequiresFlutterSdk;

  Workspace(this.allPackages, {required this.rootRequiresFlutterSdk})
    : packages = [
        for (final package in allPackages)
          if (package.isTopLevel) package,
      ];

  bool get requiresFlutterSdk =>
      rootRequiresFlutterSdk ||
      allPackages.any((package) => package.requiresFlutterSdk);
}

/// Represents a single CI task that can be run.
///
/// Each task is a concrete subclass of [Task], providing metadata about the
/// task's name, its default state, and the help message for its corresponding
/// command-line flag.
///
/// The main execution loop iterates through a list of [Task] instances. For
/// each instance, it uses [shouldRun] to determine if the task should be
/// executed based on the command-line flags, and if so, calls the [run] method.
abstract class Task {
  /// The name of the task, used for the command-line flag.
  ///
  /// For example, a name of 'analyze' corresponds to the `--[no-]analyze` flag.
  final String name;

  /// The base help message for the task's command-line flag.
  final String helpMessage;

  const Task({required this.name, required this.helpMessage});

  bool shouldRun(ArgResults argResults) {
    final useAll = argResults['all'] as bool;

    if (argResults.wasParsed(name)) {
      return argResults[name] as bool;
    }
    if (useAll) {
      return true;
    }
    return false;
  }

  Future<void> run({
    required Workspace workspace,
    required ArgResults argResults,
  });
}

/// Ensures all packages are included in the pub workspace or a reason is
/// provided why they cannot be part of the workspace.
class WorkspaceTask extends Task {
  const WorkspaceTask()
    : super(
        name: 'workspace',
        helpMessage:
            'Check that all packages are included in the pub workspace.',
      );

  @override
  Future<void> run({
    required Workspace workspace,
    required ArgResults argResults,
  }) async {
    final packagesInRepository = _packagesInRepository();
    final packagesInWorkspacePubspec = _packagesInWorkspacePubspec();

    final error = <String>[];

    if (packagesInWorkspacePubspec.missingReason.isNotEmpty) {
      error
        ..add(
          'The following packages are commented out in the workspace '
          'pubspec, but no reason is given why they cannot be part of the '
          'workspace:',
        )
        ..addAll(
          packagesInWorkspacePubspec.missingReason.map(
            (package) => ' - $package',
          ),
        )
        ..add(
          'Please add a trailing comment to their entry providing a reason '
          'for their exclusion from the workspace.',
        )
        ..add('');
    }

    final notInRepository = packagesInWorkspacePubspec.packages.difference(
      packagesInRepository,
    );
    if (notInRepository.isNotEmpty) {
      error
        ..add(
          'The following packages are listed in the workspace pubspec, but '
          'do not exist in the repository:',
        )
        ..addAll(notInRepository.map((package) => ' - $package'))
        ..add('Please remove them from the workspace pubspec.')
        ..add('');
    }

    final notInWorkspacePubspec = packagesInRepository.difference(
      packagesInWorkspacePubspec.packages,
    );
    if (notInWorkspacePubspec.isNotEmpty) {
      error
        ..add(
          'The following packages exist in the repository, but are not part '
          'of the workspace:',
        )
        ..addAll(notInWorkspacePubspec.map((package) => ' - $package'))
        ..add(
          'Please add them to the workspace. If that is not possible, add a '
          'commented out entry to the root pubspec and provide a reason why '
          'they cannot be part of the workspace as a trailing comment.',
        )
        ..add('');
    }
    if (error.isNotEmpty) {
      print(error.join('\n'));
      exit(1);
    }
  }

  Set<String> _packagesInRepository() {
    final packages = <String>{};
    final repoRootPath = repositoryRoot.toFilePath();
    final rootDir = Directory.fromUri(repositoryRoot.resolve('pkgs'));
    for (final entity in rootDir.listSync(
      recursive: true,
      followLinks: false,
    )) {
      if (entity is File && entity.path.endsWith('pubspec.yaml')) {
        if (isIgnoredPath(entity.path, rootPath: repoRootPath)) {
          // Can contain generated, build output, or symlinked pubspecs.
          continue;
        }
        packages.add(
          Uri.file(
            p.relative(entity.parent.path, from: repoRootPath),
          ).toString(),
        );
      }
    }
    return packages;
  }

  ({Set<String> packages, List<String> missingReason})
  _packagesInWorkspacePubspec() {
    final pubspecLines = File.fromUri(
      repositoryRoot.resolve('pubspec.yaml'),
    ).readAsStringSync().split('\n');
    final workspaceEntries = pubspecLines
        .skipWhile((line) => !line.trim().startsWith('workspace:'))
        .skip(1)
        .takeWhile(
          (line) =>
              line.trim().startsWith('- ') || line.trim().startsWith('# - '),
        );

    final packages = <String>{};
    final packagesWithMissingReason = <String>[];

    // Regex breakdown:
    // ^\s*       : Start of line and any leading whitespace
    // (#\s*)?    : Optional leading '#' followed by optional whitespace (Group 1)
    // -\s+       : The YAML list dash '-' and at least one space
    // ([^\s#]+)  : The actual path - any characters that aren't space or '#' (Group 2)
    // (\s*#.*)?  : Optional trailing '#' and everything after it (Group 3)
    final regex = RegExp(r'^\s*(#\s*)?-\s+([^\s#]+)(\s*#.*)?');

    for (final entry in workspaceEntries) {
      final match = regex.firstMatch(entry);

      if (match != null) {
        final hasLeadingHash = match.group(1) != null;
        final path = match.group(2);
        final trailingComment = match.group(3);

        if (hasLeadingHash) {
          if (trailingComment == null || trailingComment.trim().length < 6) {
            packagesWithMissingReason.add(path!);
          }
        }
        packages.add(path!);
      }
    }
    return (packages: packages, missingReason: packagesWithMissingReason);
  }
}

/// Fetches dependencies using `dart pub get` or `flutter pub get`.
///
/// This is a prerequisite for most other tasks.
class PubTask extends Task {
  const PubTask()
    : super(
        name: 'pub',
        helpMessage:
            'Run `dart pub get` (or `flutter pub get` when Flutter packages '
            'are in the workspace) on the root and non-workspace packages.\n'
            'Run `dart pub global activate coverage` and `dart_apitool`.',
      );

  @override
  Future<void> run({
    required Workspace workspace,
    required ArgResults argResults,
  }) async {
    final flutterEnabled = _flutterEnabled(argResults);
    if (workspace.requiresFlutterSdk && !flutterEnabled) {
      stderr.writeln(
        'Cannot run workspace `pub get` with `--no-flutter` because the '
        'workspace requires the Flutter SDK. '
        'Pass `--flutter` or `--no-pub`.',
      );
      exit(1);
    }
    const nonWorkspacePaths = [
      'pkgs/hooks_runner/test_data/native_add_version_skew/',
      'pkgs/hooks_runner/test_data/native_add_version_skew_2/',
    ];
    await _runMaybeParallel([
      () => workspace.requiresFlutterSdk
          ? _runProcess(
              'flutter',
              ['pub', 'get'],
              workingDirectory: repositoryRoot,
            )
          : _runProcess('dart', ['pub', 'get', '--directory', '.']),
      for (final path in nonWorkspacePaths)
        () => _runProcess('dart', ['pub', 'get', '--directory', path]),
    ], argResults);
  }
}

/// Packages that have slow tests.
///
/// https://github.com/dart-lang/native/issues/90#issuecomment-3879193057
const slowTestPackages = [
  'pkgs/ffigen',
  'pkgs/hooks_runner',
  'pkgs/jni',
  'pkgs/jni_util',
  'pkgs/native_toolchain_c',
  'pkgs/objective_c',
  'pkgs/swift2objc',
];

/// Runs `dart analyze` (and `flutter analyze` for Flutter packages) to find
/// static analysis issues.
class AnalyzeTask extends Task {
  const AnalyzeTask()
    : super(
        name: 'analyze',
        helpMessage:
            'Run `dart analyze` (and `flutter analyze` for Flutter packages) '
            'on the packages.',
      );

  @override
  Future<void> run({
    required Workspace workspace,
    required ArgResults argResults,
  }) async {
    final flutterEnabled = _flutterEnabled(argResults);
    final dartPaths = [
      for (final package in workspace.packages)
        if (!package.usesFlutterRuntime) package.path,
      'tool',
      'pubspec.yaml',
    ];
    final flutterPackages = [
      if (flutterEnabled)
        for (final package in workspace.packages)
          if (package.usesFlutterRuntime) package,
    ];
    if (argResults['fix'] as bool) {
      await _runMaybeParallel([
        for (final path in dartPaths)
          () => _runProcess('dart', ['fix', '--apply', path]),
      ], argResults);
    }
    await _runProcess('dart', ['analyze', '--fatal-infos', ...dartPaths]);
    for (final package in flutterPackages) {
      await _runProcess(
        workingDirectory: repositoryRoot.resolve('${package.path}/'),
        'flutter',
        ['analyze', '--no-pub', '--fatal-infos'],
      );
    }
  }
}

/// Checks for code formatting issues with `dart format`.
class FormatTask extends Task {
  const FormatTask()
    : super(name: 'format', helpMessage: 'Run `dart format` on the packages.');

  @override
  Future<void> run({
    required Workspace workspace,
    required ArgResults argResults,
  }) async {
    final fix = argResults['fix'] as bool;
    await _runProcess('dart', [
      'format',
      if (!fix) ...['--output=none', '--set-exit-if-changed'],
      for (final package in workspace.packages) package.path,
      'tool',
    ]);
  }
}

/// Runs various code generation scripts.
///
/// This is used to keep generated files in sync with their sources.
class GenerateTask extends Task {
  const GenerateTask()
    : super(name: 'generate', helpMessage: 'Run code generation scripts.');

  @override
  Future<void> run({
    required Workspace workspace,
    required ArgResults argResults,
  }) async {
    final generators = [
      'pkgs/code_assets/example/host_name/tool/ffigen.dart',
      'pkgs/code_assets/example/mini_audio/tool/ffigen.dart',
      'pkgs/code_assets/example/sqlite/tool/ffigen.dart',
      'pkgs/code_assets/example/sqlite_no_link/tool/ffigen.dart',
      'pkgs/code_assets/example/sqlite_prebuilt/tool/ffigen.dart',
      'pkgs/code_assets/example/stb_image/tool/ffigen.dart',
      'pkgs/hooks_runner/test_data/manifest_generator.dart',
      'pkgs/hooks/tool/generate_schemas.dart',
      'pkgs/hooks/tool/generate_syntax.dart',
      'pkgs/hooks/tool/normalize.dart',
      'pkgs/jni/tool/generate_primitive_arrays.dart',
      if (Platform.isMacOS) 'pkgs/objective_c/tool/ffigen.dart',
      'pkgs/pub_formats/tool/generate.dart',
      'pkgs/record_use/tool/generate_syntax.dart',
    ];
    const snippetTargets = [
      'pkgs/hooks',
      'pkgs/code_assets',
      'pkgs/data_assets',
      'pkgs/ffigen',
      'pkgs/jni',
      'pkgs/jni_util',
      'pkgs/web_assets',
      'pkgs/record_use',
      'pkgs/swift2objc',
      'pkgs/objective_c',
    ];
    final fix = argResults['fix'] as bool;
    await _runMaybeParallel([
      for (final generator in generators)
        if (_isInWorkspace(generator, workspace))
          () => _runProcess('dart', [
            generator,
            if (!fix) '--set-exit-if-changed',
          ]),
      () => _runProcess('dart', [
        'run',
        'snippet_tool',
        if (!fix) '--set-exit-if-changed',
        for (final target in snippetTargets)
          if (_isInWorkspace(target, workspace)) target,
      ]),
    ], argResults);
  }
}

bool _isInWorkspace(String path, Workspace workspace) => workspace.allPackages
    .any((pkg) => path == pkg.path || path.startsWith('${pkg.path}/'));

/// Runs the main test suite for all packages.
class TestTask extends Task {
  const TestTask()
    : super(
        name: 'test',
        helpMessage:
            'Run `dart test` (and `flutter test` for Flutter packages) on the '
            'packages.\n'
            'Implied by --coverage.',
      );

  @override
  bool shouldRun(ArgResults argResults) {
    return super.shouldRun(argResults) || coverageTask.shouldRun(argResults);
  }

  @override
  Future<void> run({
    required Workspace workspace,
    required ArgResults argResults,
  }) async {
    var packages = workspace.packages;
    if (argResults['fast'] as bool) {
      packages = [
        for (final package in packages)
          if (!slowTestPackages.any(package.path.contains)) package,
      ];
    }
    final flutterEnabled = _flutterEnabled(argResults);
    final flutterPackages = [
      if (flutterEnabled)
        for (final package in packages)
          if (package.usesFlutterRuntime) package,
    ];
    final dartPackages = [
      for (final package in packages)
        if (!package.usesFlutterRuntime) package.path,
    ];
    // Run packages with build hooks or pre-test setup commands separately from
    // their own package directory, because running `dart test` from the
    // workspace root does not run build hooks for workspace packages and
    // skips package-local `dart_test.yaml` configuration.
    // TODO(https://github.com/dart-lang/sdk/issues/63713): Remove the hook
    // workaround once `dart test` runs build hooks from the workspace root.
    const preTestCommands = {
      'pkgs/jni': ['run', 'jni:setup'],
    };
    final packagesRunFromPackageDir = [
      for (final package in dartPackages)
        if (preTestCommands.containsKey(package) ||
            File.fromUri(
              repositoryRoot.resolve('$package/hook/build.dart'),
            ).existsSync())
          package,
    ];
    final packagesRunFromRoot = [
      for (final package in dartPackages)
        if (!packagesRunFromPackageDir.contains(package)) package,
    ];
    final testUris = getUriInPackage(packagesRunFromRoot, 'test');
    final collectCoverage = coverageTask.shouldRun(argResults);
    if (collectCoverage) {
      final coverageDir = Directory.fromUri(repositoryRoot.resolve('coverage'));
      if (coverageDir.existsSync()) {
        coverageDir.deleteSync(recursive: true);
      }
    }
    final reporterArgs = _reporterArgs();

    if (testUris.isNotEmpty) {
      await _runProcess('dart', [
        'test',
        if (collectCoverage) '--coverage=./coverage',
        ...reporterArgs,
        ...testUris,
      ]);
    }

    for (final package in packagesRunFromPackageDir) {
      if (!Directory.fromUri(
        repositoryRoot.resolve('$package/test/'),
      ).existsSync()) {
        continue;
      }
      final packageDir = repositoryRoot.resolve('$package/');
      final preTestCommand = preTestCommands[package];
      if (preTestCommand != null) {
        await _runProcess(workingDirectory: packageDir, 'dart', preTestCommand);
      }
      final coveragePath = repositoryRoot
          .resolve('coverage/$package')
          .toFilePath();
      await _runProcess(workingDirectory: packageDir, 'dart', [
        'test',
        if (collectCoverage) '--coverage=$coveragePath',
        ...reporterArgs,
      ]);
    }

    for (final package in flutterPackages) {
      if (!Directory.fromUri(
        repositoryRoot.resolve('${package.path}/test/'),
      ).existsSync()) {
        continue;
      }
      final coverageFile = _flutterCoverageFile(package.path);
      if (collectCoverage) {
        coverageFile.parent.createSync(recursive: true);
      }
      await _runProcess(
        workingDirectory: repositoryRoot.resolve('${package.path}/'),
        'flutter',
        [
          'test',
          '--no-pub',
          if (collectCoverage) ...[
            '--coverage',
            '--coverage-path=${coverageFile.path}',
          ],
          ...reporterArgs,
        ],
      );
    }
  }
}

/// Runs tests and executables for all examples.
///
/// Ensures that the examples are working and up-to-date.
class ExampleTask extends Task {
  const ExampleTask()
    : super(
        name: 'example',
        helpMessage: 'Run tests and executables for examples.',
      );

  @override
  Future<void> run({
    required Workspace workspace,
    required ArgResults argResults,
  }) async {
    const examplesWithTest = [
      'pkgs/code_assets/example/host_name/',
      'pkgs/code_assets/example/mini_audio/',
      'pkgs/code_assets/example/sqlite_no_link/',
      'pkgs/code_assets/example/sqlite_prebuilt/',
      'pkgs/code_assets/example/sqlite/',
      'pkgs/code_assets/example/stb_image/',
      'pkgs/ffigen/example/add/',
      // TODO(https://github.com/dart-lang/sdk/issues/63372): Run this on ci
      // after dev/stable support it.
      // 'pkgs/hooks_runner/test_data/treeshaking_dylib_record_use/',
      'pkgs/hooks/example/build/download_asset/',
      'pkgs/hooks/example/build/native_add_app/',
      'pkgs/hooks/example/build/native_dynamic_linking/',
      'pkgs/hooks/example/build/prebuilt_assets_example/',
      'pkgs/hooks/example/build/system_library/',
      'pkgs/hooks/example/build/use_dart_api/',
    ];
    final flutterExamples = [
      for (final package in workspace.allPackages)
        if (package.path.contains('example') && package.usesFlutterRuntime)
          package.path,
    ];
    // Run sequentially because `dart test` in a pub workspace copies to the
    // shared `<workspace_root>/.dart_tool/native_assets.yaml`.
    for (final exampleWithTest in examplesWithTest) {
      await _runProcess(
        workingDirectory: repositoryRoot.resolve(exampleWithTest),
        'dart',
        ['test'],
      );
    }

    await _runProcess(
      workingDirectory: repositoryRoot.resolve(
        'pkgs/hooks/example/build/native_add_app/',
      ),
      'dart',
      ['run'],
    );
    await _runProcess(
      workingDirectory: repositoryRoot.resolve(
        'pkgs/hooks/example/build/native_add_app/',
      ),
      'dart',
      ['build', 'cli'],
    );
    await _runProcess(
      repositoryRoot
          .resolve(
            'pkgs/hooks/example/build/native_add_app/build/cli/${Abi.current()}/bundle/bin/native_add_app${Platform.isWindows ? '.exe' : ''}',
          )
          .toFilePath(),
      [],
    );

    if (Platform.isMacOS) {
      await _runProcess(
        workingDirectory: repositoryRoot.resolve(
          'pkgs/objective_c/example/command_line/',
        ),
        'dart',
        ['run', 'lib/main.dart'],
      );
    }

    if (_flutterEnabled(argResults)) {
      final reporterArgs = _reporterArgs();
      for (final examplePath in flutterExamples) {
        final exampleDir = repositoryRoot.resolve('$examplePath/');
        await _runProcess(
          workingDirectory: exampleDir,
          'flutter',
          ['analyze', '--no-pub', '--fatal-infos'],
        );
        if (Directory.fromUri(exampleDir.resolve('test/')).existsSync()) {
          await _runProcess(
            workingDirectory: exampleDir,
            'flutter',
            ['test', '--no-pub', ...reporterArgs],
          );
        }
      }
    }
  }
}

/// Generates test coverage reports.
///
/// Depends on `pub` being run to activate the `coverage` package.
class CoverageTask extends Task {
  const CoverageTask()
    : super(
        name: 'coverage',
        helpMessage:
            'Collect coverage information on the packages.\n'
            'Implies --test.',
      );

  @override
  Future<void> run({
    required Workspace workspace,
    required ArgResults argResults,
  }) async {
    final dartPackages = [
      for (final package in workspace.packages)
        if (!package.usesFlutterRuntime) package.path,
    ];
    // Skip `format_coverage` if no pure-Dart coverage directory was produced.
    final dartCoverageDir = Directory.fromUri(
      repositoryRoot.resolve('coverage/pkgs'),
    );
    if (dartPackages.isNotEmpty && dartCoverageDir.existsSync()) {
      if (pubTask.shouldRun(argResults)) {
        await _runProcess('dart', ['pub', 'global', 'activate', 'coverage']);
      }
      // Don't rerun the tests here. Instead, rely on the TestTask producing
      // coverage information, and only format here.
      final libUris = getUriInPackage(dartPackages, 'lib');
      await _runProcess('dart', [
        'pub',
        'global',
        'run',
        'coverage:format_coverage',
        '--packages=.dart_tool/package_config.json',
        for (final libUri in libUris) '--report-on=$libUri',
        '--check-ignore',
        '--ignore-files=**/*.g.dart',
        '--lcov',
        '-o',
        './coverage/lcov.info',
        '-i',
        './coverage/pkgs/',
      ]);
    }

    if (!_flutterEnabled(argResults)) {
      return;
    }

    final flutterLcovChunks = <String>[];
    for (final package in workspace.packages) {
      if (!package.usesFlutterRuntime) continue;
      final flutterCoverageFile = _flutterCoverageFile(package.path);
      if (!flutterCoverageFile.existsSync()) continue;
      final rewritten = _rewriteFlutterLcov(
        flutterCoverageFile.readAsStringSync(),
        package.path,
      );
      if (rewritten.isNotEmpty) {
        flutterLcovChunks.add(rewritten);
      }
    }

    if (flutterLcovChunks.isNotEmpty) {
      final lcovFile = File.fromUri(
        repositoryRoot.resolve('coverage/lcov.info'),
      );
      lcovFile
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(flutterLcovChunks.join(), mode: FileMode.append);
    }
  }
}

/// Checks for leaked symbols in the public API using `dart_apitool`.
class ApiToolTask extends Task {
  const ApiToolTask()
    : super(
        name: 'apitool',
        helpMessage: 'Run `dart_apitool` to check for leaked symbols.',
      );

  @override
  bool shouldRun(ArgResults argResults) {
    if (argResults['fast'] as bool && !argResults.wasParsed(name)) {
      return false;
    }
    return super.shouldRun(argResults);
  }

  @override
  Future<void> run({
    required Workspace workspace,
    required ArgResults argResults,
  }) async {
    final dartPackages = [
      for (final package in workspace.packages)
        if (!package.usesFlutterRuntime) package.path,
    ];
    final skippedFlutterPackages = [
      for (final package in workspace.packages)
        if (package.usesFlutterRuntime) package.path,
    ];
    if (skippedFlutterPackages.isNotEmpty) {
      // dart_apitool runs on the pure Dart VM and cannot resolve `dart:ui`.
      print(
        'Skipping dart_apitool for Flutter packages: '
        '${skippedFlutterPackages.join(', ')}',
      );
    }
    if (dartPackages.isEmpty) {
      return;
    }
    if (pubTask.shouldRun(argResults)) {
      await _runProcess('dart', [
        'pub',
        'global',
        'activate',
        'dart_apitool',
        '^0.23.1',
      ]);
    }
    await _runMaybeParallel([
      for (final package in dartPackages)
        () async {
          final outputFileName = '${package.replaceAll('/', '_')}_api.json';
          await _runProcess('dart', [
            'pub',
            'global',
            'run',
            'dart_apitool:main',
            'extract',
            '--input',
            package,
            '--set-exit-on-missing-export',
            '--output',
            outputFileName,
          ]);
          // Clean up the temporary file.
          final apiJson = File.fromUri(repositoryRoot.resolve(outputFileName));
          if (apiJson.existsSync()) {
            apiJson.deleteSync();
          }
        },
    ], argResults);
  }
}

/// Checks for missing license headers.
class LicenseTask extends Task {
  const LicenseTask()
    : super(
        name: 'license',
        helpMessage: 'Check for missing license headers.',
      );

  @override
  Future<void> run({
    required Workspace workspace,
    required ArgResults argResults,
  }) async {
    final fix = argResults['fix'] as bool;
    await _runProcess('dart', [
      'tool/check_licenses.dart',
      if (!fix) '--set-exit-if-changed',
      for (final package in workspace.packages) package.path,
    ]);
  }
}

/// Checks for missing, under-promoted, over-promoted, and unused dependencies.
class DependencyValidatorTask extends Task {
  const DependencyValidatorTask()
    : super(
        name: 'dependency-validator',
        helpMessage: 'Run `dependency_validator` on the packages.',
      );

  @override
  Future<void> run({
    required Workspace workspace,
    required ArgResults argResults,
  }) async {
    await _runMaybeParallel([
      for (final package in workspace.packages)
        () => _runProcess('dart', [
          'run',
          'dependency_validator',
          '-C',
          package.path,
        ]),
    ], argResults);
  }
}

const pubTask = PubTask();
const licenseTask = LicenseTask();
const analyzeTask = AnalyzeTask();
const formatTask = FormatTask();
const generateTask = GenerateTask();
const testTask = TestTask();
const exampleTask = ExampleTask();
const coverageTask = CoverageTask();
const apiToolTask = ApiToolTask();
const workspaceTask = WorkspaceTask();
const dependencyValidatorTask = DependencyValidatorTask();

// The order of tasks is intentional.
final tasks = [
  pubTask,
  generateTask,
  licenseTask,
  analyzeTask,
  formatTask,
  dependencyValidatorTask,
  testTask,
  exampleTask,
  coverageTask,
  apiToolTask,
  workspaceTask,
];

final Uri repositoryRoot = Platform.script.resolve('../');

/// Loads all workspace packages from root `pubspec.yaml`.
Workspace loadWorkspace() {
  final pubspec =
      loadYaml(
            File.fromUri(
              repositoryRoot.resolve('pubspec.yaml'),
            ).readAsStringSync(),
          )
          as Map;
  final workspace = (pubspec['workspace'] as List).cast<String>();
  return Workspace([
    for (final packagePath in workspace) _loadWorkspacePackage(packagePath),
  ], rootRequiresFlutterSdk: _requiresFlutterSdk(pubspec));
}

WorkspacePackage _loadWorkspacePackage(String packagePath) {
  final pubspecFile = File.fromUri(
    repositoryRoot.resolve('$packagePath/pubspec.yaml'),
  );
  final pubspec = loadYaml(pubspecFile.readAsStringSync()) as Map;
  final usesFlutterRuntime = _hasFlutterSdkDependency(pubspec);
  return WorkspacePackage(
    path: packagePath,
    requiresFlutterSdk: _requiresFlutterSdk(pubspec),
    usesFlutterRuntime: usesFlutterRuntime,
  );
}

bool _requiresFlutterSdk(Map<dynamic, dynamic> pubspec) {
  final environment = pubspec['environment'];
  return _hasFlutterSdkDependency(pubspec) ||
      (environment is Map && environment['flutter'] != null);
}

bool _hasFlutterSdkDependency(Map<dynamic, dynamic> pubspec) {
  for (final section in const ['dependencies', 'dev_dependencies']) {
    final deps = pubspec[section];
    if (deps is Map) {
      for (final value in deps.values) {
        if (value is Map && value['sdk'] == 'flutter') {
          return true;
        }
      }
    }
  }
  return false;
}

bool _flutterEnabled(ArgResults argResults) => argResults['flutter'] as bool;

List<String> _reporterArgs() => [
  if (Platform.environment['GITHUB_ACTIONS'] != null) '--reporter=github',
];

File _flutterCoverageFile(String packagePath) {
  final sanitized = packagePath.replaceAll(RegExp(r'[/\\]'), '_');
  return File.fromUri(
    repositoryRoot.resolve('coverage/flutter/$sanitized.lcov.info'),
  );
}

/// Rewrites `SF:` source file paths in Flutter LCOV output to normalized
/// absolute paths (matching `format_coverage`) and filters out `*.g.dart`.
String _rewriteFlutterLcov(String lcov, String packagePath) {
  final packageDirPath = repositoryRoot.resolve('$packagePath/').toFilePath();
  final buffer = StringBuffer();
  final recordLines = <String>[];
  String? sourceFile;

  for (final line in const LineSplitter().convert(lcov)) {
    if (line.startsWith('SF:')) {
      final rawPath = line.substring(3);
      final normalizedPath = p.isAbsolute(rawPath)
          ? p.normalize(rawPath)
          : p.normalize(p.join(packageDirPath, rawPath));
      sourceFile = normalizedPath;
      recordLines.add('SF:$normalizedPath');
    } else {
      recordLines.add(line);
    }

    if (line == 'end_of_record') {
      if (sourceFile == null || !sourceFile.endsWith('.g.dart')) {
        for (final recordLine in recordLines) {
          buffer.writeln(recordLine);
        }
      }
      recordLines.clear();
      sourceFile = null;
    }
  }

  return buffer.toString();
}

List<String> getUriInPackage(List<String> packages, String subdir) {
  final testUris = <String>[];
  for (final package in packages) {
    final packageTestDirectory = Directory.fromUri(
      repositoryRoot.resolve(package /*might end without slash*/),
    ).uri.resolve('$subdir/');
    if (Directory.fromUri(packageTestDirectory).existsSync()) {
      final relativePath = packageTestDirectory.toFilePath().replaceAll(
        repositoryRoot.toFilePath(),
        '',
      );
      testUris.add(relativePath);
    }
  }
  return testUris;
}

Future<void> _runMaybeParallel(
  List<Future<void> Function()> tasks,
  ArgResults argResults,
) async {
  if (argResults['fast'] as bool) {
    await Future.wait(tasks.map((task) => task()));
  } else {
    for (final task in tasks) {
      await task();
    }
  }
}

Future<void> _runProcess(
  String executable,
  List<String> arguments, {
  Uri? workingDirectory,
}) async {
  var commandString = '$executable ${arguments.join(' ')}';
  if (workingDirectory != null) {
    commandString = 'cd ${workingDirectory.toFilePath()} && $commandString';
  }
  print('+$commandString');
  final Process process;
  try {
    process = await Process.start(
      executable,
      arguments,
      workingDirectory: workingDirectory?.toFilePath(),
      // On Windows, `flutter` is a `.bat` wrapper and requires a shell.
      runInShell: Platform.isWindows && executable == 'flutter',
      // Support stderr and stdout directly to the output. This enables
      // `dart test` and friends to replace the last line. Also those tools can
      // detect properly if they run in an interactive terminal.
      mode: ProcessStartMode.inheritStdio,
    );
  } on ProcessException catch (e) {
    if (executable == 'flutter') {
      stderr.writeln(
        'Failed to start `flutter` ($e). Ensure the Flutter SDK is installed '
        'and on PATH, or pass `--no-flutter` to skip Flutter tasks.',
      );
      exit(1);
    }
    rethrow;
  }
  final exitCode = await process.exitCode;

  if (exitCode != 0) {
    print('+$commandString failed with exitCode $exitCode.');
    exit(exitCode);
  }
}
