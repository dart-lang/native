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
        runPackageName: 'native_add',
        includeDevDependencies: false,
      );
      expect(packagesWithHook.length, 1);
      final (buildPlan, _) = (await nativeAssetsBuildPlanner.makeBuildHookPlan(
        runPackageName: 'native_add',
        includeDevDependencies: false,
      )).success;
      expect(buildPlan.length, 1);
      expect(buildPlan.single.name, 'native_add');
    });
  });

  for (final existing in [true, false]) {
    final runPackageName = existing ? 'some_dev_dep' : 'does_not_exist';
    test('runPackageName $runPackageName', () async {
      await inTempDir((tempUri) async {
        await copyTestProjects(targetUri: tempUri);
        final nativeAddUri = tempUri.resolve('native_add/');

        // First, run `pub get`, we need pub to resolve our dependencies.
        await runPubGet(workingDirectory: nativeAddUri, logger: logger);

        final packageLayout = await PackageLayout.fromWorkingDirectory(
          const LocalFileSystem(),
          nativeAddUri,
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
        final (
          buildPlan,
          _,
        ) = (await nativeAssetsBuildPlanner.makeBuildHookPlan(
          runPackageName: runPackageName,
          includeDevDependencies: false,
        )).success;
        expect(buildPlan.length, 0);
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
        final (
          buildPlan,
          _,
        ) = (await nativeAssetsBuildPlanner.makeBuildHookPlan(
          runPackageName: runPackageName,
          includeDevDependencies: includeDevDependencies,
        )).success;
        expect(buildPlan.length, includeDevDependencies ? 1 : 0);
      });
    });
  }

  test('PackageGraph.subGraph handles devDeps, duplicates, and cycles', () {
    final graph = PackageGraph(
      {
        'app': ['a'],
        'a': ['b'],
        'b': ['a'],
        'dev': ['dev_dep'],
        'dev_dep': [],
        'dev_of_dev': [],
        'unrelated': [],
      },
      devDependencies: {
        'app': ['a', 'dev'],
        'dev': ['dev_of_dev'],
      },
    );

    final withoutDev = graph.subGraph('app', includeDevDependencies: false);
    expect(withoutDev.vertices, unorderedEquals(['app', 'a', 'b']));
    expect(withoutDev.neighborsOf('app'), ['a']);

    final withDev = graph.subGraph('app', includeDevDependencies: true);
    expect(
      withDev.vertices,
      unorderedEquals(['app', 'a', 'b', 'dev', 'dev_dep']),
    );
    expect(withDev.neighborsOf('app'), ['a', 'dev']);
    expect(withDev.neighborsOf('dev'), ['dev_dep']);

    final missing = graph.subGraph('missing', includeDevDependencies: true);
    expect(missing.vertices, isEmpty);
  });

  test('PackageGraph.subGraphFromRoots parses roots and handles devDeps', () {
    final graph = PackageGraph.fromPackageGraphJson({
      'configVersion': 1,
      'roots': ['app1', 'app2'],
      'packages': [
        {
          'name': 'app1',
          'dependencies': ['shared'],
          'devDependencies': ['dev1'],
        },
        {
          'name': 'app2',
          'dependencies': ['b'],
          'devDependencies': ['dev2'],
        },
        {'name': 'shared', 'dependencies': <String>[]},
        {'name': 'b', 'dependencies': <String>[]},
        {
          'name': 'dev1',
          'dependencies': <String>[],
          'devDependencies': ['dev_of_dev'],
        },
        {'name': 'dev2', 'dependencies': <String>[]},
        {'name': 'dev_of_dev', 'dependencies': <String>[]},
        {'name': 'unrelated', 'dependencies': <String>[]},
      ],
    });
    expect(graph.roots, ['app1', 'app2']);

    final withoutDev = graph.subGraphFromRoots(
      ['app1', 'app2', 'app1', 'missing'],
      includeDevDependencies: false,
    );
    expect(withoutDev.roots, ['app1', 'app2']);
    expect(
      withoutDev.vertices,
      unorderedEquals(['app1', 'app2', 'shared', 'b']),
    );

    final withDev = graph.subGraphFromRoots(
      graph.roots,
      includeDevDependencies: true,
    );
    expect(
      withDev.vertices,
      unorderedEquals(['app1', 'app2', 'shared', 'b', 'dev1', 'dev2']),
    );

    final empty = graph.subGraphFromRoots(
      ['missing'],
      includeDevDependencies: true,
    );
    expect(empty.vertices, isEmpty);
    expect(empty.roots, isEmpty);
  });
}
