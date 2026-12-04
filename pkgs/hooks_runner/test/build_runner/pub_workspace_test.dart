// Copyright (c) 2025, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:convert';
import 'dart:io';

import 'package:file/file.dart' as pkg_file;
import 'package:file/local.dart';
import 'package:hooks_runner/hooks_runner.dart';
import 'package:test/test.dart';

import '../helpers.dart';
import 'helpers.dart';

const Timeout longTimeout = Timeout(Duration(minutes: 5));

void main() async {
  late Uri tempUri;
  setUp(() async {
    tempUri = await tempDirForTest();
    await copyTestProjects(targetUri: tempUri, addDependencyOverrides: false);
  });

  Future<void> makePubWorkspace(List<String> packages) async {
    for (final package in packages) {
      final packageUri = tempUri.resolve('$package/');
      final pubspecUri = packageUri.resolve('pubspec.yaml');
      var pubspec = await File.fromUri(pubspecUri).readAsString();
      pubspec += '''

resolution: workspace
''';
      await File.fromUri(pubspecUri).writeAsString(pubspec);
    }

    final workspacePubSpecUri = tempUri.resolve('pubspec.yaml');
    var workspacePubSpec = '''
name: dart_lang_native_workspace

environment:
  sdk: '>=3.10.0 <4.0.0'

workspace:
''';
    for (final package in packages) {
      workspacePubSpec +=
          '''
  - $package/
''';
    }
    workspacePubSpec += '''

dependency_overrides:
''';
    const packagesToOverride = [
      'code_assets',
      'data_assets',
      'hooks',
      'native_toolchain_c',
      'record_use',
    ];
    for (final package in packagesToOverride) {
      workspacePubSpec +=
          '''
  $package:
    path: ${pkgNativeAssetsBuilderUri.resolve('../$package/').toFilePath()}
''';
    }

    printOnFailure(workspacePubSpecUri.toString());
    printOnFailure(workspacePubSpec);
    await File.fromUri(workspacePubSpecUri).writeAsString(workspacePubSpec);

    await runPubGet(workingDirectory: tempUri, logger: logger);
  }

  test('pub workspaces', timeout: longTimeout, () async {
    final packageUri = tempUri.resolve('named_add_renamed/');
    await Directory.fromUri(
      tempUri.resolve('native_add/'),
    ).rename(packageUri.toFilePath());
    await makePubWorkspace([
      'dart_app',
      'native_subtract',
      // Do not fail on package with different name than directory
      'named_add_renamed',
      // Do not fail on issues on packages not in dependencies.
      'cyclic_package_1',
      'cyclic_package_2',
    ]);

    (await buildCodeAssets(packageUri, runPackageName: 'native_add')).success;
    final buildDirectory = tempUri.resolve('.dart_tool/hooks_runner/');
    final buildDirs =
        Directory.fromUri(buildDirectory)
            .listSync()
            .whereType<Directory>()
            .map((e) => e.uri.pathSegments.lastWhere((e) => e.isNotEmpty))
            .toList()
          ..sort();
    expect(buildDirs, contains('native_add'));
    // Do not build packages not in dependencies of runPackageName.
    expect(buildDirs, isNot(contains('native_subtract')));

    final logs = <String>[];
    (await buildCodeAssets(
      tempUri.resolve('dart_app/'),
      capturedLogs: logs,
    )).success;
    // Reuse hook results of other packages in the same workspace
    expect(logs.join('\n'), contains('Skipping build for native_add'));
  });

  test('packagesWithBuildHooks', timeout: longTimeout, () async {
    const fileSystem = LocalFileSystem();
    final packageUri = tempUri.resolve('no_hook/');
    await makePubWorkspace([
      // Some package that has no hooks and has no dependencies with hooks.
      'no_hook',
      // Some unrelated package with native assets.
      'dart_app',
      'native_add',
      'native_subtract',
    ]);
    final packageLayout = await PackageLayout.fromWorkingDirectory(
      fileSystem,
      packageUri,
    );
    final buildRunner = NativeAssetsBuildRunner(
      logger: logger,
      dartExecutable: dartExecutable,
      fileSystem: fileSystem,
      packageLayout: packageLayout,
    );
    for (final (runPackageName, packagesWithBuildHooks) in [
      ('no_hook', <String>[]),
      ('dart_app', ['native_add', 'native_subtract']),
    ]) {
      expect(
        await buildRunner.packagesWithBuildHooks(
          runPackageName: runPackageName,
          includeDevDependencies: false,
        ),
        equals(packagesWithBuildHooks),
      );
    }
  });

  test('packagesWithLinkHooks', timeout: longTimeout, () async {
    const fileSystem = LocalFileSystem();
    final packageUri = tempUri.resolve('no_hook/');
    await makePubWorkspace([
      // Some package that has no hooks and has no dependencies with hooks.
      'no_hook',
      // Packages with build hooks only.
      'dart_app',
      'native_add',
      'native_subtract',
      // A package with a link hook only (no build hook).
      'no_asset_for_link',
      // A link-only package depending on another link-only package.
      'link_inverse_app',
      'link_inverse_package',
    ]);
    final packageLayout = await PackageLayout.fromWorkingDirectory(
      fileSystem,
      packageUri,
    );
    final builder = NativeAssetsBuildRunner(
      logger: logger,
      dartExecutable: dartExecutable,
      fileSystem: fileSystem,
      packageLayout: packageLayout,
    );
    for (final (runPackageName, expectedBuildHooks, expectedLinkHooks) in [
      ('no_hook', <String>[], <String>[]),
      ('dart_app', ['native_add', 'native_subtract'], <String>[]),
      ('no_asset_for_link', <String>[], ['no_asset_for_link']),
      (
        'link_inverse_app',
        <String>[],
        ['link_inverse_app', 'link_inverse_package'],
      ),
    ]) {
      expect(
        await builder.packagesWithBuildHooks(
          runPackageName: runPackageName,
          includeDevDependencies: false,
        ),
        unorderedEquals(expectedBuildHooks),
      );
      expect(
        await builder.packagesWithLinkHooks(
          runPackageName: runPackageName,
          includeDevDependencies: false,
        ),
        unorderedEquals(expectedLinkHooks),
      );
    }
  });

  test(
    'single runner shares workspace planner across '
    '(runPackageName, includeDevDependencies)',
    timeout: longTimeout,
    () async {
      final countingFs = _CountingFileSystem(const LocalFileSystem());
      final packageUri = tempUri.resolve('dev_dependency_with_hook/');
      await makePubWorkspace(['dev_dependency_with_hook', 'native_add']);
      final packageLayout = await PackageLayout.fromWorkingDirectory(
        const LocalFileSystem(),
        packageUri,
      );
      final buildRunner = NativeAssetsBuildRunner(
        logger: logger,
        dartExecutable: dartExecutable,
        fileSystem: countingFs,
        packageLayout: packageLayout,
      );
      expect(
        await buildRunner.packagesWithBuildHooks(
          runPackageName: 'dev_dependency_with_hook',
          includeDevDependencies: false,
        ),
        isEmpty,
      );
      expect(
        await buildRunner.packagesWithBuildHooks(
          runPackageName: 'dev_dependency_with_hook',
          includeDevDependencies: true,
        ),
        equals(['native_add']),
      );
      expect(
        await buildRunner.packagesWithBuildHooks(
          runPackageName: 'native_add',
          includeDevDependencies: false,
        ),
        equals(['native_add']),
      );
      expect(
        await buildRunner.packagesWithBuildHooks(
          runPackageName: 'dev_dependency_with_hook',
          includeDevDependencies: true,
        ),
        equals(['native_add']),
      );

      final packageGraphPath = packageLayout.packageConfigUri
          .resolve('package_graph.json')
          .toFilePath();
      expect(countingFs.readAsStringCounts[packageGraphPath], 1);
      final hookExistsCounts = {
        for (final entry in countingFs.existsCounts.entries)
          if (entry.key.endsWith('hook${Platform.pathSeparator}build.dart'))
            entry.key: entry.value,
      };
      expect(hookExistsCounts, isNotEmpty);
      expect(hookExistsCounts.values, everyElement(1));
    },
  );
}

class _CountingFileSystem extends pkg_file.ForwardingFileSystem {
  final readAsStringCounts = <String, int>{};
  final existsCounts = <String, int>{};

  _CountingFileSystem(super.delegate);

  @override
  pkg_file.File file(dynamic path) => _CountingFile(delegate.file(path), this);
}

class _CountingFile
    extends pkg_file.ForwardingFileSystemEntity<pkg_file.File, File>
    with pkg_file.ForwardingFile {
  @override
  final File delegate;

  @override
  final _CountingFileSystem fileSystem;

  _CountingFile(this.delegate, this.fileSystem);

  @override
  pkg_file.Directory wrapDirectory(Directory delegate) =>
      throw UnimplementedError();

  @override
  pkg_file.File wrapFile(File delegate) => _CountingFile(delegate, fileSystem);

  @override
  pkg_file.Link wrapLink(Link delegate) => throw UnimplementedError();

  @override
  Future<bool> exists() {
    fileSystem.existsCounts.update(path, (v) => v + 1, ifAbsent: () => 1);
    return delegate.exists();
  }

  @override
  Future<String> readAsString({Encoding encoding = utf8}) {
    fileSystem.readAsStringCounts.update(path, (v) => v + 1, ifAbsent: () => 1);
    return delegate.readAsString(encoding: encoding);
  }
}
