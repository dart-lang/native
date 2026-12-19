// Copyright (c) 2022, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

@Tags(['bindings'])
library;

import 'dart:io';

import 'package:io/io.dart';
import 'package:jni_util/jni_util.dart' as jni_util;
import 'package:jnigen/src/util/part_file.dart';
import 'package:path/path.dart' hide equals;
import 'package:test/test.dart';

import 'test_util/test_util.dart';

void _copyPathSync(String from, String to) {
  switch (FileSystemEntity.typeSync(from)) {
    case FileSystemEntityType.directory:
      copyPathSync(from, to);
    case FileSystemEntityType.file:
      File(from).copySync(to);
    default:
      throw StateError('Expected file or directory at $from');
  }
}

void testDartApiExample({
  required String exampleName,
  required String generatorScriptPath,
  required String outputPath,
  bool isLargeTest = false,
}) {
  test(
    'Generate and compare bindings for $exampleName',
    timeout: const Timeout.factor(10),
    () async {
      final examplePath = join('example', exampleName);
      final targetPath = join(examplePath, outputPath);

      final tempDir = getTempDir('jnigen_example_');
      addTearDown(() => tempDir.deleteSync(recursive: true));

      final targetPaths = [targetPath];

      if (FileSystemEntity.isFileSync(targetPath)) {
        targetPaths.add(
          partFileUri(File(targetPath).uri).toFilePath(),
        );
      }

      final backupDir = Directory(join(tempDir.path, 'backup'))..createSync();

      for (final path in targetPaths) {
        final backupPath = join(backupDir.path, basename(path));
        _copyPathSync(path, backupPath);
      }

      addTearDown(() {
        for (final path in targetPaths) {
          final targetDir = Directory(path);
          final targetFile = File(path);

          if (targetDir.existsSync()) {
            targetDir.deleteSync(recursive: true);
          } else if (targetFile.existsSync()) {
            targetFile.deleteSync();
          }

          final backupPath = join(backupDir.path, basename(path));
          _copyPathSync(backupPath, path);
        }
      });

      final generatorResult = await Process.run(
        Platform.resolvedExecutable,
        ['run', generatorScriptPath],
        workingDirectory: examplePath,
        environment: jni_util.javaEnvironment,
      );
      if (generatorResult.exitCode != 0) {
        fail(
          'Generator script ($generatorScriptPath) failed for $exampleName '
          'with exit code ${generatorResult.exitCode}.\n'
          'stdout:\n${generatorResult.stdout}\n'
          'stderr:\n${generatorResult.stderr}',
        );
      }

      // Copy the backup before calling comparePaths because comparePaths runs
      // `dart format` in place on its first argument when a diff is found.
      final beforeDir = Directory(join(tempDir.path, 'before'))..createSync();

      for (final path in targetPaths) {
        final backupPath = join(backupDir.path, basename(path));
        final beforePath = join(beforeDir.path, basename(path));

        _copyPathSync(backupPath, beforePath);
        comparePaths(beforePath, path);
      }
    },
    tags: isLargeTest ? largeTestTag : null,
  );
}

void main() async {
  await checkLocallyBuiltDependencies();
  testDartApiExample(
    exampleName: 'in_app_java',
    generatorScriptPath: join('tool', 'jnigen.dart'),
    outputPath: join('lib', 'android_utils.g.dart'),
    isLargeTest: true,
  );
  testDartApiExample(
    exampleName: 'pdfbox_plugin',
    generatorScriptPath: join('tool', 'jnigen.dart'),
    outputPath: join('lib', 'src', 'third_party'),
    isLargeTest: false,
  );
  testDartApiExample(
    exampleName: 'notification_plugin',
    generatorScriptPath: join('tool', 'jnigen.dart'),
    outputPath: join('lib', 'notifications.g.dart'),
    isLargeTest: true,
  );
  testDartApiExample(
    exampleName: 'kotlin_plugin',
    generatorScriptPath: join('tool', 'jnigen.dart'),
    outputPath: join('lib', 'kotlin_bindings.g.dart'),
    isLargeTest: true,
  );
  testDartApiExample(
    exampleName: 'maven_libs',
    generatorScriptPath: join('tool', 'jnigen.dart'),
    outputPath: join('lib', 'maven_libs_bindings.g.dart'),
    isLargeTest: true,
  );
  testDartApiExample(
    exampleName: 'maven_libs_groovy',
    generatorScriptPath: join('tool', 'jnigen.dart'),
    outputPath: join('lib', 'maven_libs_bindings.g.dart'),
    isLargeTest: true,
  );
}
