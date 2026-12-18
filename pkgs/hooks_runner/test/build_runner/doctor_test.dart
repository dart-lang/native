// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

// ignore_for_file: experimental_member_use

import 'dart:io';

import 'package:file/local.dart';
import 'package:hooks/hooks.dart';
import 'package:hooks_runner/hooks_runner.dart';
import 'package:package_config/package_config.dart';
import 'package:test/test.dart';

import '../helpers.dart';
import 'helpers.dart';

const Timeout longTimeout = Timeout(Duration(minutes: 5));

void main() async {
  test(
    'doctor hook runs across dependency graph, is not cached, and reports '
    'crashes',
    timeout: longTimeout,
    () async {
      await inTempDir((tempUri) async {
        await copyTestProjects(targetUri: tempUri);
        final doctorAppUri = tempUri.resolve('doctor_app/');
        final counterFile = File.fromUri(
          tempUri.resolve('doctor_counter/counter.txt'),
        );

        await runPubGet(workingDirectory: doctorAppUri, logger: logger);

        // With includeDevDependencies: true (default), doctor_app runs:
        // - doctor_counter (dependency, success)
        // - doctor_app (root, partial)
        // - fail_build (dev_dependency, throws uncaught exception -> crash)
        final packageLayout = await PackageLayout.fromWorkingDirectory(
          const LocalFileSystem(),
          doctorAppUri,
        );
        final runner = DoctorHookRunner(
          logger: logger,
          dartExecutable: dartExecutable,
          fileSystem: const LocalFileSystem(),
          packageLayout: packageLayout,
        );

        final packages = await runner.packagesWithDoctorHooks();
        expect(packages, ['doctor_app', 'doctor_counter', 'fail_build']);

        // First run.
        final result1 = (await runner.run()).success;
        expect(result1.packageResults.map((r) => r.packageName), [
          'doctor_app',
          'doctor_counter',
          'fail_build',
        ]);
        for (final packageResult in result1.packageResults) {
          expect(packageResult.duration, greaterThan(Duration.zero));
        }
        final appPackageResult = result1.packageResults.firstWhere(
          (r) => r.packageName == 'doctor_app',
        );
        expect(appPackageResult.dependencyPath, ['doctor_app']);
        expect(appPackageResult.isDevDependency, isFalse);
        expect(appPackageResult.retainingRoots, ['doctor_app']);

        final counterPackageResult = result1.packageResults.firstWhere(
          (r) => r.packageName == 'doctor_counter',
        );
        expect(counterPackageResult.dependencyPath, [
          'doctor_app',
          'doctor_counter',
        ]);
        expect(counterPackageResult.isDevDependency, isFalse);
        expect(counterPackageResult.retainingRoots, ['doctor_app']);

        final failPackageResult = result1.packageResults.firstWhere(
          (r) => r.packageName == 'fail_build',
        );
        expect(failPackageResult.dependencyPath, ['doctor_app', 'fail_build']);
        expect(failPackageResult.isDevDependency, isTrue);
        expect(failPackageResult.retainingRoots, ['doctor_app']);

        final counterResult1 = _validationsFor(
          result1,
          'doctor_counter',
        ).single;
        expect(counterResult1.title, 'Counter Tool');
        expect(counterResult1.type, DoctorValidationType.success);
        expect(counterResult1.statusInfo, 'Run 1');
        expect(counterResult1.messages.single.message, 'Counter tool found');

        final appResult1 = _validationsFor(result1, 'doctor_app').single;
        expect(appResult1.title, 'App Tool');
        expect(appResult1.type, DoctorValidationType.partial);

        final crashResult1 = _crashFor(result1, 'fail_build');
        expect(crashResult1.reason, DoctorHookCrashReason.nonZeroExit);
        expect(crashResult1.statusInfo, 'the doctor check crashed');
        expect(
          crashResult1.messages.map((m) => m.message).join('\n'),
          contains('Unhandled exception in doctor hook'),
        );

        // Second run: doctor hooks must not be cached and should execute again.
        final result2 = (await runner.run()).success;
        final counterResult2 = _validationsFor(
          result2,
          'doctor_counter',
        ).single;
        expect(counterResult2.statusInfo, 'Run 2');
        expect(counterFile.readAsStringSync(), '2');
      });
    },
  );

  test(
    'doctor hook across pub workspace without runPackageName',
    timeout: longTimeout,
    () async {
      await inTempDir((tempUri) async {
        await copyTestProjects(
          targetUri: tempUri,
          addDependencyOverrides: false,
        );
        final packages = [
          'no_hook',
          'doctor_app',
          'doctor_counter',
          'fail_build',
        ];
        for (final package in packages) {
          final pubspecUri = tempUri.resolve('$package/pubspec.yaml');
          final pubspec = await File.fromUri(pubspecUri).readAsString();
          await File.fromUri(
            pubspecUri,
          ).writeAsString('$pubspec\nresolution: workspace\n');
        }

        final workspacePubspecUri = tempUri.resolve('pubspec.yaml');
        var workspacePubspec = '''
name: dart_lang_native_workspace

environment:
  sdk: '>=3.10.0 <4.0.0'

workspace:
  - no_hook/
  - doctor_app/
  - doctor_counter/
  - fail_build/

dependency_overrides:
''';
        for (final pkg in [
          'code_assets',
          'data_assets',
          'hooks',
          'native_toolchain_c',
          'record_use',
        ]) {
          workspacePubspec +=
              '''
  $pkg:
    path: ${pkgNativeAssetsBuilderUri.resolve('../$pkg/').toFilePath()}
''';
        }
        workspacePubspec += '''
hooks:
  user_defines:
    doctor_app:
      custom_hint: Custom hint from workspace pubspec
''';
        await File.fromUri(workspacePubspecUri).writeAsString(workspacePubspec);

        await runPubGet(workingDirectory: tempUri, logger: logger);

        final packageConfigUri = tempUri.resolve(
          '.dart_tool/package_config.json',
        );
        final packageConfig = await loadPackageConfigUri(packageConfigUri);
        final packageLayout = PackageLayout.fromPackageConfig(
          const LocalFileSystem(),
          packageConfig,
          packageConfigUri,
        );
        final runner = DoctorHookRunner(
          logger: logger,
          dartExecutable: dartExecutable,
          fileSystem: const LocalFileSystem(),
          packageLayout: packageLayout,
          userDefines: UserDefines(workspacePubspec: workspacePubspecUri),
        );

        expect(
          await runner.packagesWithDoctorHooks(includeDevDependencies: false),
          ['doctor_app', 'doctor_counter', 'fail_build'],
        );
        final result = (await runner.run(
          includeDevDependencies: false,
        )).success;
        expect(result.packageResults.map((r) => r.packageName), [
          'doctor_app',
          'doctor_counter',
          'fail_build',
        ]);
        for (final packageResult in result.packageResults) {
          expect(packageResult.dependencyPath, [packageResult.packageName]);
          expect(packageResult.isDevDependency, isFalse);
          expect(
            packageResult.retainingRoots,
            packageResult.packageName == 'doctor_counter'
                ? ['doctor_app', 'doctor_counter']
                : [packageResult.packageName],
          );
        }
        final appValidation = _validationsFor(result, 'doctor_app').single;
        expect(
          appValidation.messages.single.message,
          'Custom hint from workspace pubspec',
        );
      });
    },
  );

  test(
    'doctor hook with malformed output, schema error, or compile error '
    'converts to crash validation result',
    timeout: longTimeout,
    () async {
      await inTempDir((tempUri) async {
        await copyTestProjects(targetUri: tempUri);
        final packageUri = tempUri.resolve('wrong_build_output/');
        final hookFile = File.fromUri(packageUri.resolve('hook/doctor.dart'));

        await runPubGet(workingDirectory: packageUri, logger: logger);

        final packageLayout = await PackageLayout.fromWorkingDirectory(
          const LocalFileSystem(),
          packageUri,
        );
        final runner = DoctorHookRunner(
          logger: logger,
          dartExecutable: dartExecutable,
          fileSystem: const LocalFileSystem(),
          packageLayout: packageLayout,
        );

        // 1. Malformed JSON output -> readOutputJsonFromUri failure.
        final result1 = (await runner.run()).success;
        final crash1 = _crashFor(result1, 'wrong_build_output');
        expect(crash1.reason, DoctorHookCrashReason.invalidOutput);
        expect(crash1.statusInfo, 'the doctor check produced invalid output');

        // 2. Valid JSON with invalid DoctorOutput schema ->
        // ProtocolBase.validateDoctorOutput failure.
        final hookContents = await hookFile.readAsString();
        await hookFile.writeAsString(
          hookContents.replaceAll(
            '{not valid json',
            '{"validations": "not a list"}',
          ),
        );
        final result2 = (await runner.run()).success;
        final crash2 = _crashFor(result2, 'wrong_build_output');
        expect(crash2.reason, DoctorHookCrashReason.invalidOutput);
        expect(crash2.statusInfo, 'the doctor check produced invalid output');
        expect(
          crash2.messages.map((m) => m.message).join('\n'),
          contains('Expected a List<Object?>?'),
        );

        // 3. Compile error in hook/doctor.dart ->
        // HookCompiler.compileHookForPackageCached failure.
        await hookFile.writeAsString('void main() { invalid dart syntax }');
        final result3 = (await runner.run()).success;
        final crash3 = _crashFor(result3, 'wrong_build_output');
        expect(crash3.reason, DoctorHookCrashReason.compileFailed);
        expect(crash3.statusInfo, 'hook/doctor.dart failed to compile');

        // 4. Deleting hook/doctor.dart -> empty doctorPlan returns empty
        // DoctorResult.
        await hookFile.delete();
        final runnerEmpty = DoctorHookRunner(
          logger: logger,
          dartExecutable: dartExecutable,
          fileSystem: const LocalFileSystem(),
          packageLayout: packageLayout,
        );
        final result4 = (await runnerEmpty.run()).success;
        expect(result4.packageResults, isEmpty);
      });
    },
  );

  test('packagesWithDoctorHooks includeDevDependencies', () async {
    await inTempDir((tempUri) async {
      await copyTestProjects(targetUri: tempUri);
      final packageUri = tempUri.resolve('doctor_app/');
      await runPubGet(workingDirectory: packageUri, logger: logger);

      final packageLayout = await PackageLayout.fromWorkingDirectory(
        const LocalFileSystem(),
        packageUri,
      );
      final runner = DoctorHookRunner(
        logger: logger,
        dartExecutable: dartExecutable,
        fileSystem: const LocalFileSystem(),
        packageLayout: packageLayout,
      );
      expect(await runner.packagesWithDoctorHooks(), [
        'doctor_app',
        'doctor_counter',
        'fail_build',
      ]);
      expect(
        await runner.packagesWithDoctorHooks(includeDevDependencies: false),
        ['doctor_app', 'doctor_counter'],
      );
    });
  });

  test('doctor runner allows cyclic dependencies', () async {
    await inTempDir((tempUri) async {
      await copyTestProjects(targetUri: tempUri);
      final package1Uri = tempUri.resolve('cyclic_package_1/');
      final package2Uri = tempUri.resolve('cyclic_package_2/');
      for (final uri in [package1Uri, package2Uri]) {
        await File.fromUri(
          uri.resolve('hook/doctor.dart'),
        ).writeAsString('void main(List<String> args) {}\n');
      }

      await runPubGet(workingDirectory: package1Uri, logger: logger);

      final packageLayout = await PackageLayout.fromWorkingDirectory(
        const LocalFileSystem(),
        package1Uri,
      );
      final runner = DoctorHookRunner(
        logger: logger,
        dartExecutable: dartExecutable,
        fileSystem: const LocalFileSystem(),
        packageLayout: packageLayout,
      );
      expect(await runner.packagesWithDoctorHooks(), [
        'cyclic_package_1',
        'cyclic_package_2',
      ]);
    });
  });

  test(
    'directory lock failure converts to crash without aborting other hooks',
    timeout: longTimeout,
    () async {
      await inTempDir((tempUri) async {
        await copyTestProjects(targetUri: tempUri);
        final doctorAppUri = tempUri.resolve('doctor_app/');
        await runPubGet(workingDirectory: doctorAppUri, logger: logger);

        final packageLayout = await PackageLayout.fromWorkingDirectory(
          const LocalFileSystem(),
          doctorAppUri,
        );
        // Block lock file creation for doctor_counter by creating a directory
        // at the .lock path so opening it throws a FileSystemException.
        await Directory.fromUri(
          packageLayout.dartToolHooksRunner.resolve(
            'doctor_counter/doctor/.lock',
          ),
        ).create(recursive: true);

        final runner = DoctorHookRunner(
          logger: logger,
          dartExecutable: dartExecutable,
          fileSystem: const LocalFileSystem(),
          packageLayout: packageLayout,
        );

        final result = (await runner.run(
          includeDevDependencies: false,
        )).success;
        final counterCrash = _crashFor(result, 'doctor_counter');
        expect(counterCrash.reason, DoctorHookCrashReason.fileSystemError);
        expect(counterCrash.statusInfo, 'the doctor check crashed');
        expect(
          counterCrash.messages.single.message,
          contains('file system error'),
        );

        // Sibling hook still runs and reports its result.
        final appValidation = _validationsFor(result, 'doctor_app').single;
        expect(appValidation.title, 'App Tool');
        expect(appValidation.type, DoctorValidationType.partial);
      });
    },
  );

  test(
    'hanging doctor hook times out and converts to crash without aborting '
    'other hooks',
    timeout: longTimeout,
    () async {
      await inTempDir((tempUri) async {
        await copyTestProjects(targetUri: tempUri);
        final doctorAppUri = tempUri.resolve('doctor_app/');
        final doctorCounterUri = tempUri.resolve('doctor_counter/');
        final hangFlag = File.fromUri(doctorCounterUri.resolve('hang.flag'));
        await File.fromUri(
          doctorCounterUri.resolve('hook/doctor.dart'),
        ).writeAsString('''
// ignore_for_file: experimental_member_use

import 'dart:io';

import 'package:hooks/hooks.dart';

void main(List<String> arguments) async {
  await doctor(arguments, (input, output) async {
    if (File.fromUri(input.packageRoot.resolve('hang.flag')).existsSync()) {
      await Future<void>.delayed(const Duration(minutes: 10));
    }
    output.addValidation(
      DoctorValidationResult(
        title: 'Counter Tool',
        type: DoctorValidationType.success,
      ),
    );
  });
}
''');
        await runPubGet(workingDirectory: doctorAppUri, logger: logger);

        final packageLayout = await PackageLayout.fromWorkingDirectory(
          const LocalFileSystem(),
          doctorAppUri,
        );
        // First run compiles and caches both hooks so the second run exercises
        // execution timeout deterministically without compile time variance.
        final warmupRunner = DoctorHookRunner(
          logger: logger,
          dartExecutable: dartExecutable,
          fileSystem: const LocalFileSystem(),
          packageLayout: packageLayout,
        );
        final warmupResult = (await warmupRunner.run(
          includeDevDependencies: false,
        )).success;
        expect(
          _validationsFor(warmupResult, 'doctor_counter').single.type,
          DoctorValidationType.success,
        );

        await hangFlag.writeAsString('hang');
        final timeoutRunner = DoctorHookRunner(
          logger: logger,
          dartExecutable: dartExecutable,
          fileSystem: const LocalFileSystem(),
          packageLayout: packageLayout,
          singleHookTimeout: const Duration(seconds: 2),
        );
        final result = (await timeoutRunner.run(
          includeDevDependencies: false,
        )).success;

        final counterTimeout = _crashFor(result, 'doctor_counter');
        expect(counterTimeout.reason, DoctorHookCrashReason.timeout);
        expect(counterTimeout.statusInfo, 'the doctor check timed out');
        expect(
          counterTimeout.messages.single.message,
          contains('timed out after 2s while running hook/doctor.dart.'),
        );

        // Sibling hook still completes and reports its normal result.
        final appValidation = _validationsFor(result, 'doctor_app').single;
        expect(appValidation.title, 'App Tool');
        expect(appValidation.type, DoctorValidationType.partial);
      });
    },
  );

  test('DoctorResult sorts packageResults alphabetically by packageName', () {
    final result = DoctorResult(
      packageResults: [
        const PackageDoctorSuccess(
          packageName: 'pkg_z',
          validations: [],
          duration: Duration.zero,
        ),
        const PackageDoctorCrash(
          packageName: 'pkg_a',
          duration: Duration.zero,
          reason: DoctorHookCrashReason.timeout,
          statusInfo: 'timed out',
          messages: [],
        ),
        const PackageDoctorSuccess(
          packageName: 'pkg_m',
          validations: [],
          duration: Duration.zero,
        ),
      ],
    );
    expect(result.packageResults.map((r) => r.packageName), [
      'pkg_a',
      'pkg_m',
      'pkg_z',
    ]);
  });

  test(
    'maxConcurrency caps concurrent hook execution',
    timeout: longTimeout,
    () async {
      await inTempDir((tempUri) async {
        await copyTestProjects(targetUri: tempUri);
        final doctorAppUri = tempUri.resolve('doctor_app/');
        final doctorCounterUri = tempUri.resolve('doctor_counter/');
        final logFile = File.fromUri(tempUri.resolve('concurrency.log'));
        final escapedLogPath = logFile.path.replaceAll(r'\', r'\\');

        for (final (pkgUri, title) in [
          (doctorAppUri, 'App Tool'),
          (doctorCounterUri, 'Counter Tool'),
        ]) {
          await File.fromUri(pkgUri.resolve('hook/doctor.dart')).writeAsString(
            '''
// ignore_for_file: experimental_member_use

import 'dart:io';

import 'package:hooks/hooks.dart';

void main(List<String> arguments) async {
  await doctor(arguments, (input, output) async {
    final log = File('$escapedLogPath');
    log.writeAsStringSync('start:\${input.packageName}\\n', mode: FileMode.append);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    log.writeAsStringSync('end:\${input.packageName}\\n', mode: FileMode.append);
    output.addValidation(
      DoctorValidationResult(
        title: '$title',
        type: DoctorValidationType.success,
      ),
    );
  });
}
''',
          );
        }

        await runPubGet(workingDirectory: doctorAppUri, logger: logger);
        final packageLayout = await PackageLayout.fromWorkingDirectory(
          const LocalFileSystem(),
          doctorAppUri,
        );

        expect(
          () => DoctorHookRunner(
            logger: logger,
            dartExecutable: dartExecutable,
            fileSystem: const LocalFileSystem(),
            packageLayout: packageLayout,
            maxConcurrency: 0,
          ),
          throwsArgumentError,
        );

        final runner = DoctorHookRunner(
          logger: logger,
          dartExecutable: dartExecutable,
          fileSystem: const LocalFileSystem(),
          packageLayout: packageLayout,
          maxConcurrency: 1,
        );
        final result = (await runner.run(
          includeDevDependencies: false,
        )).success;
        expect(result.packageResults.map((r) => r.packageName), [
          'doctor_app',
          'doctor_counter',
        ]);

        final events = logFile.readAsLinesSync();
        expect(events, [
          'start:doctor_app',
          'end:doctor_app',
          'start:doctor_counter',
          'end:doctor_counter',
        ]);
      });
    },
  );
}

List<DoctorValidationResult> _validationsFor(
  DoctorResult result,
  String packageName,
) {
  final packageResult = result.packageResults.singleWhere(
    (r) => r.packageName == packageName,
  );
  expect(packageResult, isA<PackageDoctorSuccess>());
  return (packageResult as PackageDoctorSuccess).validations;
}

PackageDoctorCrash _crashFor(DoctorResult result, String packageName) {
  final packageResult = result.packageResults.singleWhere(
    (r) => r.packageName == packageName,
  );
  expect(packageResult, isA<PackageDoctorCrash>());
  return packageResult as PackageDoctorCrash;
}
