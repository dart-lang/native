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

  test(
    'PackageGraph.retainingInfoFromRoots prefers regular deps over dev deps '
    'and tracks retaining roots',
    () {
      final graph = PackageGraph.fromPackageGraphJson({
        'configVersion': 1,
        'roots': ['app_b', 'app_a'],
        'packages': [
          {
            'name': 'app_a',
            'dependencies': ['mid1', 'tie_z', 'tie_a'],
            'devDependencies': ['leaf', 'dev_only', 'regular_and_dev'],
          },
          {
            'name': 'app_b',
            'dependencies': ['mid2', 'regular_and_dev'],
            'devDependencies': ['dev_short'],
          },
          {
            'name': 'mid1',
            'dependencies': ['mid1_b'],
          },
          {
            'name': 'mid1_b',
            'dependencies': ['leaf'],
          },
          {
            'name': 'mid2',
            'dependencies': ['leaf'],
          },
          {'name': 'regular_and_dev', 'dependencies': <String>[]},
          {
            'name': 'tie_a',
            'dependencies': ['tied'],
          },
          {
            'name': 'tie_z',
            'dependencies': ['tied'],
          },
          {'name': 'tied', 'dependencies': <String>[]},
          {
            'name': 'leaf',
            'dependencies': ['app_a'], // cycle back to root
          },
          {
            'name': 'dev_only',
            'dependencies': ['dev_mid'],
            'devDependencies': ['ignored_dev_of_dev'],
          },
          {
            'name': 'dev_mid',
            'dependencies': ['shared_dev_leaf'],
          },
          {
            'name': 'dev_short',
            'dependencies': ['shared_dev_leaf'],
          },
          {'name': 'shared_dev_leaf', 'dependencies': <String>[]},
          {'name': 'ignored_dev_of_dev', 'dependencies': <String>[]},
          {'name': 'unreachable', 'dependencies': <String>[]},
        ],
      });

      void expectInfo(
        Map<String, RetainingInfo> infoByPackage,
        String package,
        List<String> expectedPath, {
        required bool isDevDependency,
        required List<String> retainingRoots,
      }) {
        final entry = infoByPackage[package];
        expect(entry, isNotNull, reason: 'Expected info for $package');
        expect(entry!.dependencyPath, expectedPath);
        expect(entry.isDevDependency, isDevDependency);
        expect(entry.retainingRoots, retainingRoots);
      }

      final withDev = graph.retainingInfoFromRoots(
        includeDevDependencies: true,
      );
      expectInfo(
        withDev,
        'app_a',
        ['app_a'],
        isDevDependency: false,
        // app_b reaches app_a via mid2 -> leaf -> app_a cycle.
        retainingRoots: ['app_a', 'app_b'],
      );
      expectInfo(
        withDev,
        'app_b',
        ['app_b'],
        isDevDependency: false,
        retainingRoots: ['app_b'],
      );
      // Shortest regular path wins over both longer regular path and direct
      // dev_dependency from app_a.
      expectInfo(
        withDev,
        'leaf',
        ['app_b', 'mid2', 'leaf'],
        isDevDependency: false,
        retainingRoots: ['app_a', 'app_b'],
      );
      // Reached via regular dep from app_b and dev dep from app_a: regular path
      // wins, and both roots retain it when includeDevDependencies is true.
      expectInfo(
        withDev,
        'regular_and_dev',
        ['app_b', 'regular_and_dev'],
        isDevDependency: false,
        retainingRoots: ['app_a', 'app_b'],
      );
      // Deterministic alphabetical tie-breaking.
      expectInfo(
        withDev,
        'tied',
        ['app_a', 'tie_a', 'tied'],
        isDevDependency: false,
        // app_b also reaches tied via mid2 -> leaf -> app_a -> tie_a -> tied.
        retainingRoots: ['app_a', 'app_b'],
      );
      // Dev-only packages record shortest dev path, isDevDependency: true, and
      // all roots that reach them.
      expectInfo(
        withDev,
        'dev_only',
        ['app_a', 'dev_only'],
        isDevDependency: true,
        retainingRoots: ['app_a'],
      );
      expectInfo(
        withDev,
        'shared_dev_leaf',
        ['app_b', 'dev_short', 'shared_dev_leaf'],
        isDevDependency: true,
        retainingRoots: ['app_a', 'app_b'],
      );
      expect(withDev.containsKey('ignored_dev_of_dev'), isFalse);
      expect(withDev.containsKey('unreachable'), isFalse);

      final withoutDev = graph.retainingInfoFromRoots(
        includeDevDependencies: false,
      );
      expectInfo(
        withoutDev,
        'leaf',
        ['app_b', 'mid2', 'leaf'],
        isDevDependency: false,
        retainingRoots: ['app_a', 'app_b'],
      );
      expectInfo(
        withoutDev,
        'regular_and_dev',
        ['app_b', 'regular_and_dev'],
        isDevDependency: false,
        retainingRoots: ['app_b'],
      );
      expect(withoutDev.containsKey('dev_only'), isFalse);
      expect(withoutDev.containsKey('shared_dev_leaf'), isFalse);

      final noRoots = PackageGraph({
        'a': ['b'],
        'b': [],
      });
      expect(
        noRoots.retainingInfoFromRoots(includeDevDependencies: true),
        isEmpty,
      );
    },
  );
}
