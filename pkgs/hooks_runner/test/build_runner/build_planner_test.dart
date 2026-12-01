// Copyright (c) 2023, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';

import 'package:file/local.dart';
import 'package:hooks_runner/hooks_runner.dart';
import 'package:hooks_runner/src/build_runner/build_planner.dart';
import 'package:test/test.dart';

import '../helpers.dart';
import 'helpers.dart';

void main() async {
  test('build dependency graph fromPackageRoot', () async {
    await inTempDir((tempUri) async {
      await copyTestProjects(targetUri: tempUri);
      final nativeAddUri = tempUri.resolve('native_add/');

      // First, run `pub get`, we need pub to resolve our dependencies.
      await runPubGet(workingDirectory: nativeAddUri, logger: logger);

      final packageLayout = await PackageLayout.fromWorkingDirectory(
        const LocalFileSystem(),
        nativeAddUri,
        'native_add',
        includeDevDependencies: false,
      );
      final nativeAssetsBuildPlanner =
          await NativeAssetsBuildPlanner.fromPackageConfigUri(
            packageConfigUri: nativeAddUri.resolve(
              '.dart_tool/package_config.json',
            ),
            dartExecutable: Uri.file(Platform.resolvedExecutable),
            logger: logger,
            packageLayout: packageLayout,
            fileSystem: const LocalFileSystem(),
          );
      final packagesWithHook = await nativeAssetsBuildPlanner.packagesWithHook(
        .build,
      );
      expect(packagesWithHook.length, 1);
      final buildPlan = await nativeAssetsBuildPlanner.makeBuildHookPlan();
      expect(buildPlan.success.length, 1);
      expect(buildPlan.success.single.name, 'native_add');
    });
  });

  for (final existing in [true, false]) {
    final runPackageName = existing ? 'ffigen' : 'does_not_exist';
    test('runPackageName $runPackageName', () async {
      await inTempDir((tempUri) async {
        await copyTestProjects(targetUri: tempUri);
        final nativeAddUri = tempUri.resolve('native_add/');

        // First, run `pub get`, we need pub to resolve our dependencies.
        await runPubGet(workingDirectory: nativeAddUri, logger: logger);

        final packageLayout = await PackageLayout.fromWorkingDirectory(
          const LocalFileSystem(),
          nativeAddUri,
          runPackageName,
          includeDevDependencies: false,
        );
        final nativeAssetsBuildPlanner =
            await NativeAssetsBuildPlanner.fromPackageConfigUri(
              packageConfigUri: nativeAddUri.resolve(
                '.dart_tool/package_config.json',
              ),
              dartExecutable: Uri.file(Platform.resolvedExecutable),
              logger: logger,
              packageLayout: packageLayout,
              fileSystem: const LocalFileSystem(),
            );
        final buildPlan = await nativeAssetsBuildPlanner.makeBuildHookPlan();
        expect(buildPlan.success.length, 0);
      });
    });
  }

  for (final includeDevDependencies in [true, false]) {
    test('includeDevDependencies $includeDevDependencies', () async {
      const runPackageName = 'dev_dependency_with_hook';
      await inTempDir((tempUri) async {
        await copyTestProjects(targetUri: tempUri);
        final nativeAddUri = tempUri.resolve('$runPackageName/');

        // First, run `pub get`, we need pub to resolve our dependencies.
        await runPubGet(workingDirectory: nativeAddUri, logger: logger);

        final packageLayout = await PackageLayout.fromWorkingDirectory(
          const LocalFileSystem(),
          nativeAddUri,
          runPackageName,
          includeDevDependencies: includeDevDependencies,
        );
        final nativeAssetsBuildPlanner =
            await NativeAssetsBuildPlanner.fromPackageConfigUri(
              packageConfigUri: nativeAddUri.resolve(
                '.dart_tool/package_config.json',
              ),
              dartExecutable: Uri.file(Platform.resolvedExecutable),
              logger: logger,
              packageLayout: packageLayout,
              fileSystem: const LocalFileSystem(),
            );
        final buildPlan = await nativeAssetsBuildPlanner.makeBuildHookPlan();
        expect(buildPlan.success.length, includeDevDependencies ? 1 : 0);
      });
    });

    test(
      'doctor plan includeDevDependencies $includeDevDependencies',
      () async {
        const packageName = 'doctor_app';
        await inTempDir((tempUri) async {
          await copyTestProjects(targetUri: tempUri);
          final packageUri = tempUri.resolve('$packageName/');

          await runPubGet(workingDirectory: packageUri, logger: logger);

          final packageLayout =
              (await PackageLayout.forDoctorFromWorkingDirectory(
                const LocalFileSystem(),
                packageUri,
                includeDevDependencies: includeDevDependencies,
              ))!;
          final nativeAssetsBuildPlanner =
              await NativeAssetsBuildPlanner.fromPackageConfigUri(
                packageConfigUri: packageUri.resolve(
                  '.dart_tool/package_config.json',
                ),
                dartExecutable: Uri.file(Platform.resolvedExecutable),
                logger: logger,
                packageLayout: packageLayout,
                fileSystem: const LocalFileSystem(),
              );
          final packagesWithHook = await nativeAssetsBuildPlanner
              .packagesWithHook(.doctor);
          expect(packagesWithHook.length, includeDevDependencies ? 3 : 2);
          final doctorPlan = await nativeAssetsBuildPlanner
              .makeDoctorHookPlan();
          expect(doctorPlan.success.length, includeDevDependencies ? 3 : 2);
        });
      },
    );
  }

  test('doctor plan allows cyclic dependencies', () async {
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

      final packageLayout = (await PackageLayout.forDoctorFromWorkingDirectory(
        const LocalFileSystem(),
        package1Uri,
      ))!;
      final nativeAssetsBuildPlanner =
          await NativeAssetsBuildPlanner.fromPackageConfigUri(
            packageConfigUri: package1Uri.resolve(
              '.dart_tool/package_config.json',
            ),
            dartExecutable: Uri.file(Platform.resolvedExecutable),
            logger: logger,
            packageLayout: packageLayout,
            fileSystem: const LocalFileSystem(),
          );
      final doctorPlan = await nativeAssetsBuildPlanner.makeDoctorHookPlan();
      expect(doctorPlan.isSuccess, isTrue);
      expect(doctorPlan.success.map((p) => p.name), [
        'cyclic_package_1',
        'cyclic_package_2',
      ]);
    });
  });
}
