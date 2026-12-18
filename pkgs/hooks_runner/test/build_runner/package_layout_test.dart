// Copyright (c) 2023, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'package:file/local.dart';
import 'package:file/memory.dart';
import 'package:hooks_runner/hooks_runner.dart';
import 'package:test/test.dart';

import '../helpers.dart';
import 'helpers.dart';

void main() async {
  test('fromWorkingDirectory', () async {
    await inTempDir((tempUri) async {
      await copyTestProjects(targetUri: tempUri);
      final nativeAddUri = tempUri.resolve('native_add/');

      // First, run `pub get`, we need pub to resolve our dependencies.
      await runPubGet(workingDirectory: nativeAddUri, logger: logger);

      const fileSystem = LocalFileSystem();
      final packageLayout = await PackageLayout.fromWorkingDirectory(
        fileSystem,
        nativeAddUri,
      );
      final packageLayout2 = PackageLayout.fromPackageConfig(
        fileSystem,
        packageLayout.packageConfig,
        packageLayout.packageConfigUri,
      );
      expect(packageLayout.packageConfigUri, packageLayout2.packageConfigUri);
    });
  });

  group('findPackageConfig', () {
    test('ignores stray ancestor .dart_tool without pubspec.yaml', () async {
      final fileSystem = MemoryFileSystem.test();
      final homeDir = fileSystem.directory('/home/user')
        ..createSync(recursive: true);
      homeDir.childDirectory('.dart_tool').childFile('package_config.json')
        ..createSync(recursive: true)
        ..writeAsStringSync('{"configVersion": 2, "packages": []}');
      final downloadsDir = homeDir.childDirectory('Downloads')..createSync();

      expect(
        await PackageLayout.findPackageConfig(fileSystem, downloadsDir.uri),
        isNull,
      );
      expect(
        await PackageLayout.findPackageConfig(fileSystem, homeDir.uri),
        isNull,
      );
    });

    test('resolves single package from root and subdirectories', () async {
      final fileSystem = MemoryFileSystem.test();
      final projectDir = fileSystem.directory('/work/app')
        ..createSync(recursive: true);
      projectDir.childFile('pubspec.yaml').writeAsStringSync('name: app\n');
      final packageConfig =
          projectDir
              .childDirectory('.dart_tool')
              .childFile('package_config.json')
            ..createSync(recursive: true)
            ..writeAsStringSync('{"configVersion": 2, "packages": []}');
      final subDir = projectDir.childDirectory('lib/src')
        ..createSync(recursive: true);

      expect(
        await PackageLayout.findPackageConfig(fileSystem, projectDir.uri),
        packageConfig.uri,
      );
      expect(
        await PackageLayout.findPackageConfig(fileSystem, subDir.uri),
        packageConfig.uri,
      );
      // Also works when URI omits a trailing slash.
      expect(
        await PackageLayout.findPackageConfig(
          fileSystem,
          Uri.parse('file:///work/app'),
        ),
        packageConfig.uri,
      );
    });

    test(
      'resolves pub workspace from root, members, and nested members',
      () async {
        final fileSystem = MemoryFileSystem.test();
        final wsDir = fileSystem.directory('/ws')..createSync(recursive: true);
        wsDir
            .childFile('pubspec.yaml')
            .writeAsStringSync('name: ws\nworkspace:\n  - pkgs/a\n');
        final packageConfig =
            wsDir.childDirectory('.dart_tool').childFile('package_config.json')
              ..createSync(recursive: true)
              ..writeAsStringSync('{"configVersion": 2, "packages": []}');

        final pkgA = wsDir.childDirectory('pkgs/a')
          ..createSync(recursive: true);
        pkgA
            .childFile('pubspec.yaml')
            .writeAsStringSync(
              'name: a\nresolution: workspace\nworkspace:\n  - example\n',
            );
        final pkgALib = pkgA.childDirectory('lib')..createSync();
        final exampleDir = pkgA.childDirectory('example')..createSync();
        exampleDir
            .childFile('pubspec.yaml')
            .writeAsStringSync('name: a_example\nresolution: workspace\n');
        final docsDir = wsDir.childDirectory('docs')..createSync();

        for (final dir in [wsDir, pkgA, pkgALib, exampleDir, docsDir]) {
          expect(
            await PackageLayout.findPackageConfig(fileSystem, dir.uri),
            packageConfig.uri,
            reason: 'Expected workspace config for ${dir.path}',
          );
        }
      },
    );

    test(
      'stops at unresolved nested project instead of leaking to parent',
      () async {
        final fileSystem = MemoryFileSystem.test();
        final parentDir = fileSystem.directory('/ws')
          ..createSync(recursive: true);
        parentDir
            .childFile('pubspec.yaml')
            .writeAsStringSync('name: ws\nworkspace:\n  - pkgs/a\n');
        parentDir.childDirectory('.dart_tool').childFile('package_config.json')
          ..createSync(recursive: true)
          ..writeAsStringSync('{"configVersion": 2, "packages": []}');

        // Standalone nested package (no `resolution: workspace`, no pub get).
        final nestedDir = parentDir.childDirectory('standalone')..createSync();
        nestedDir
            .childFile('pubspec.yaml')
            .writeAsStringSync('name: standalone\n');
        final nestedSubDir = nestedDir.childDirectory('lib')..createSync();

        expect(
          await PackageLayout.findPackageConfig(fileSystem, nestedDir.uri),
          isNull,
        );
        expect(
          await PackageLayout.findPackageConfig(fileSystem, nestedSubDir.uri),
          isNull,
        );
      },
    );

    test(
      'returns null for resolution: workspace without workspace ancestor',
      () async {
        final fileSystem = MemoryFileSystem.test();
        final parentDir = fileSystem.directory('/parent')
          ..createSync(recursive: true);
        parentDir.childFile('pubspec.yaml').writeAsStringSync('name: parent\n');
        parentDir.childDirectory('.dart_tool').childFile('package_config.json')
          ..createSync(recursive: true)
          ..writeAsStringSync('{"configVersion": 2, "packages": []}');

        final orphanDir = parentDir.childDirectory('orphan')..createSync();
        orphanDir
            .childFile('pubspec.yaml')
            .writeAsStringSync('name: orphan\nresolution: workspace\n');

        expect(
          await PackageLayout.findPackageConfig(fileSystem, orphanDir.uri),
          isNull,
        );
      },
    );

    test('returns null on malformed pubspec.yaml without leaking up', () async {
      final fileSystem = MemoryFileSystem.test();
      final parentDir = fileSystem.directory('/parent')
        ..createSync(recursive: true);
      parentDir.childFile('pubspec.yaml').writeAsStringSync('name: parent\n');
      parentDir.childDirectory('.dart_tool').childFile('package_config.json')
        ..createSync(recursive: true)
        ..writeAsStringSync('{"configVersion": 2, "packages": []}');

      final brokenDir = parentDir.childDirectory('broken')..createSync();
      brokenDir.childFile('pubspec.yaml').writeAsStringSync(': [invalid yaml');

      expect(
        await PackageLayout.findPackageConfig(fileSystem, brokenDir.uri),
        isNull,
      );
    });

    test('handles Windows drive root and paths', () async {
      final fileSystem = MemoryFileSystem.test(style: FileSystemStyle.windows);
      final dir = fileSystem.directory(r'C:\Users\dev\Downloads')
        ..createSync(recursive: true);

      expect(
        await PackageLayout.findPackageConfig(fileSystem, dir.uri),
        isNull,
      );

      final appDir = fileSystem.directory(r'C:\Users\dev\app')
        ..createSync(recursive: true);
      appDir.childFile('pubspec.yaml').writeAsStringSync('name: app\n');
      final packageConfig =
          appDir.childDirectory('.dart_tool').childFile('package_config.json')
            ..createSync(recursive: true)
            ..writeAsStringSync('{"configVersion": 2, "packages": []}');
      final subDir = appDir.childDirectory('lib')..createSync();

      expect(
        await PackageLayout.findPackageConfig(fileSystem, subDir.uri),
        packageConfig.uri,
      );
    });
  });

  group('fromWorkingDirectory with MemoryFileSystem', () {
    test('uses FileSystem loader and validates package_graph.json', () async {
      final fileSystem = MemoryFileSystem.test();
      final dir = fileSystem.directory('/some/empty/dir')
        ..createSync(recursive: true);

      await expectLater(
        PackageLayout.fromWorkingDirectory(fileSystem, dir.uri),
        throwsStateError,
      );

      // A stray .dart_tool/ without a matching pubspec.yaml still throws.
      final dotDartTool = fileSystem.directory('/some/.dart_tool')
        ..createSync(recursive: true);
      dotDartTool
          .childFile('package_config.json')
          .writeAsStringSync('{"configVersion": 2, "packages": []}');
      await expectLater(
        PackageLayout.fromWorkingDirectory(fileSystem, dir.uri),
        throwsStateError,
      );

      // With pubspec.yaml but without a sibling package_graph.json it throws.
      fileSystem.file('/some/pubspec.yaml').writeAsStringSync('name: some\n');
      await expectLater(
        PackageLayout.fromWorkingDirectory(fileSystem, dir.uri),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('package_graph.json'),
          ),
        ),
      );

      // Once package_graph.json is present, it loads from MemoryFileSystem.
      dotDartTool
          .childFile('package_graph.json')
          .writeAsStringSync(
            '{"configVersion": 1, "packages": [], "roots": []}',
          );
      final layout = await PackageLayout.fromWorkingDirectory(
        fileSystem,
        dir.uri,
      );
      expect(
        layout.packageConfigUri,
        dotDartTool.childFile('package_config.json').uri,
      );
      expect(layout.packageConfig.packages, isEmpty);
    });
  });
}
