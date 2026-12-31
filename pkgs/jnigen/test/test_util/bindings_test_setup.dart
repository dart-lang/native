// Copyright (c) 2022, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

// Tests on generated code.
//
// Both the simple java example & jackson core classes example have tests in
// same file, because the test runner will reuse the process, which leads to
// reuse of the old JVM with old classpath if we have separate tests with
// different classpaths.

import 'dart:io';

import 'package:jni/jni.dart';
import 'package:jnigen/src/util/dart_executable.dart';
import 'package:path/path.dart' hide equals;

import 'test_util.dart';

final simplePackageTest = join('test', 'simple_package_test');
final jacksonCoreTest = join('test', 'jackson_core_test');
final kotlinTest = join('test', 'kotlin_test');
final stubTest = join('test', 'stub_test');
final jniJar = join('build', 'jni_libs', 'jni.jar');

final simplePackageTestJava = join(simplePackageTest, 'java');
final kotlinTestKotlin = join(kotlinTest, 'kotlin');
final stubTestJava = join(stubTest, 'java');

late Directory tempClassDir;

Future<void> bindingsTestSetup() async {
  await runCommand(dartExecutable, [
    'run',
    'jni:setup',
  ]);
  tempClassDir =
      Directory.current.createTempSync('jnigen_runtime_test_classpath_');
  await compileJavaFiles(Directory(simplePackageTestJava), tempClassDir);
  await compileJavaFiles(Directory(stubTestJava), tempClassDir);
  await runCommand(dartExecutable, [
    'run',
    join(jacksonCoreTest, 'generate.dart'),
  ]);

  final jacksonJars = await getJarPaths(join(jacksonCoreTest, 'third_party'));

  final kotlinTargetSubdir = join('target', 'runtime_test');
  await runCommand(
    'mvn',
    ['package', '-Dbuild.dir=$kotlinTargetSubdir'],
    workingDirectory: kotlinTestKotlin,
    runInShell: true,
  );
  // Jar including Kotlin runtime and dependencies.
  final kotlinTestJar = join(
    kotlinTestKotlin,
    kotlinTargetSubdir,
    'kotlin_test-jar-with-dependencies.jar',
  );

  if (!Platform.isAndroid) {
    Jni.spawnIfNotExists(
      dylibDir: join('build', 'jni_libs'),
      classPath: [
        jniJar,
        tempClassDir.path,
        ...jacksonJars,
        kotlinTestJar,
      ],
      jvmOptions: [
        '-Xcheck:jni',
        // Disable HotSpot PerfData to avoid its process-wide fchdir() to
        // /tmp/hsperfdata_* during JNI_CreateJavaVM racing with concurrent
        // Dart test isolates resolving relative paths.
        '-XX:-UsePerfData',
      ],
    );
  }
}

void bindingsTestTeardown() {
  tempClassDir.deleteSync(recursive: true);
}
