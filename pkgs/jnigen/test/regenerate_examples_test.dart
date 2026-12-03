// Copyright (c) 2022, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

@Tags(['bindings'])
library;

import 'dart:io';

import 'package:io/io.dart';
import 'package:jni_util/jni_util.dart' as jni_util;
import 'package:path/path.dart' hide equals;
import 'package:test/test.dart';

import 'test_util/test_util.dart';

final _androidBuildScriptPaths = [
  join('android', 'build.gradle'),
  join('android', 'app', 'build.gradle.kts'),
  join('example', 'android', 'build.gradle'),
  join('example', 'android', 'app', 'build.gradle.kts'),
];

void _copyEntry(String from, String to, {required bool isDirectory}) {
  if (isDirectory) {
    copyPathSync(from, to);
  } else {
    File(from).copySync(to);
  }
}

void testDartApiExample({
  required String exampleName,
  required String generatorScriptPath,
  required String outputPath,
  bool isDirectory = false,
  bool isLargeTest = false,
}) {
  test(
    'Generate and compare bindings for $exampleName',
    timeout: const Timeout.factor(10),
    () async {
      final examplePath = join('example', exampleName);
      final targetPath = join(examplePath, outputPath);
      final buildScriptsBefore = [
        for (final relPath in _androidBuildScriptPaths)
          if (File(join(examplePath, relPath)) case final file
              when file.existsSync())
            (file, file.readAsStringSync()),
      ];
      addTearDown(() {
        for (final (file, before) in buildScriptsBefore) {
          if (!file.existsSync() || file.readAsStringSync() != before) {
            file.writeAsStringSync(before);
          }
          final oldFile = File('${file.path}.old');
          if (oldFile.existsSync()) {
            oldFile.deleteSync();
          }
        }
      });

      final tempDir = getTempDir('jnigen_example_');
      addTearDown(() => tempDir.deleteSync(recursive: true));

      final backupPath = join(tempDir.path, 'backup_${basename(outputPath)}');
      _copyEntry(targetPath, backupPath, isDirectory: isDirectory);
      addTearDown(() {
        if (isDirectory) {
          final targetDir = Directory(targetPath);
          if (targetDir.existsSync()) {
            targetDir.deleteSync(recursive: true);
          }
        }
        _copyEntry(backupPath, targetPath, isDirectory: isDirectory);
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
      final beforePath = join(tempDir.path, 'before_${basename(outputPath)}');
      _copyEntry(backupPath, beforePath, isDirectory: isDirectory);
      comparePaths(beforePath, targetPath);

      for (final (file, before) in buildScriptsBefore) {
        expect(
          file.readAsStringSync(),
          before,
          reason: '${file.path} in $exampleName was modified by '
              '$generatorScriptPath',
        );
        expect(
          File('${file.path}.old').existsSync(),
          isFalse,
          reason: '${file.path}.old in $exampleName was left behind by '
              '$generatorScriptPath',
        );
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
    isDirectory: true,
    isLargeTest: false,
  );
  testDartApiExample(
    exampleName: 'notification_plugin',
    generatorScriptPath: join('tool', 'jnigen.dart'),
    outputPath: join('lib', 'notifications.dart'),
    isLargeTest: true,
  );
  testDartApiExample(
    exampleName: 'kotlin_plugin',
    generatorScriptPath: join('tool', 'jnigen.dart'),
    outputPath: join('lib', 'kotlin_bindings.dart'),
    isLargeTest: true,
  );
  testDartApiExample(
    exampleName: 'maven_libs',
    generatorScriptPath: join('tool', 'jnigen.dart'),
    outputPath: join('lib', 'maven_libs_bindings.dart'),
    isLargeTest: true,
  );
  testDartApiExample(
    exampleName: 'maven_libs_groovy',
    generatorScriptPath: join('tool', 'jnigen.dart'),
    outputPath: join('lib', 'maven_libs_bindings.dart'),
    isLargeTest: true,
  );
}
