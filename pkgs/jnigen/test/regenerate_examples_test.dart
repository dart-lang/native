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

void _copyPathSync(String from, String to) {
  final type = FileSystemEntity.typeSync(from);
  if (type == FileSystemEntityType.file) {
    File(to).parent.createSync(recursive: true);
    File(from).copySync(to);
  } else if (type == FileSystemEntityType.directory) {
    copyPathSync(from, to);
  } else {
    throw StateError('Expected file or directory at $from');
  }
}

void _deletePathSync(String target) {
  final type = FileSystemEntity.typeSync(target);
  if (type == FileSystemEntityType.file) {
    File(target).deleteSync();
  } else if (type == FileSystemEntityType.directory) {
    Directory(target).deleteSync(recursive: true);
  }
}

final _androidBuildScriptPaths = [
  join('android', 'build.gradle'),
  join('android', 'build.gradle.kts'),
  join('android', 'app', 'build.gradle'),
  join('android', 'app', 'build.gradle.kts'),
  join('example', 'android', 'build.gradle'),
  join('example', 'android', 'build.gradle.kts'),
  join('example', 'android', 'app', 'build.gradle'),
  join('example', 'android', 'app', 'build.gradle.kts'),
];

void testDartApiExample(
    {required String exampleName,
    required String generatorScriptPath,
    required String outputPath,
    bool isLargeTest = false}) {
  test(
    'Generate and compare bindings for $exampleName',
    timeout: const Timeout.factor(10),
    () async {
      final examplePath = join('example', exampleName);
      final targetPath = join(examplePath, outputPath);
      final buildScriptsBefore = {
        for (final relPath in _androidBuildScriptPaths)
          if (File(join(examplePath, relPath)).existsSync())
            relPath: File(join(examplePath, relPath)).readAsStringSync(),
      };
      final tempDir = getTempDir('jnigen_example_');
      final snapshotPath = join(tempDir.path, basename(outputPath));
      _copyPathSync(targetPath, snapshotPath);
      try {
        final generatorResult = await Process.run(
            Platform.resolvedExecutable, ['run', generatorScriptPath],
            workingDirectory: examplePath,
            environment: jni_util.javaEnvironment);
        if (generatorResult.exitCode != 0) {
          fail(
              'Generator script ($generatorScriptPath) failed for $exampleName '
              'with exit code ${generatorResult.exitCode}.\n'
              'stdout:\n${generatorResult.stdout}\n'
              'stderr:\n${generatorResult.stderr}');
        }
        comparePaths(snapshotPath, targetPath);
        for (final MapEntry(key: relPath, value: before)
            in buildScriptsBefore.entries) {
          final file = File(join(examplePath, relPath));
          expect(
            file.existsSync(),
            isTrue,
            reason: 'Expected $relPath in $exampleName to exist after running '
                '$generatorScriptPath',
          );
          expect(
            file.readAsStringSync(),
            before,
            reason:
                '$relPath in $exampleName was modified by $generatorScriptPath',
          );
        }
      } finally {
        try {
          _deletePathSync(targetPath);
          _copyPathSync(snapshotPath, targetPath);
        } finally {
          for (final MapEntry(key: relPath, value: before)
              in buildScriptsBefore.entries) {
            final file = File(join(examplePath, relPath));
            if (!file.existsSync() || file.readAsStringSync() != before) {
              file.writeAsStringSync(before);
            }
            final oldFile = File('${file.path}.old');
            if (oldFile.existsSync()) {
              oldFile.deleteSync();
            }
          }
          tempDir.deleteSync(recursive: true);
        }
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
