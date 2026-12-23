// Copyright (c) 2022, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

// TODO(#43): Address concurrently building summarizer.
//
// In the current state summarizer has to be built before tests, which run
// concurrently. Ignoring coverage for this file until that issue is addressed.
//
// coverage:ignore-file

import 'dart:io';

import 'package:jni_util/jni_util.dart' as jni_util;
import 'package:path/path.dart';

import '../logging/logging.dart';
import '../util/find_package.dart';
import 'gradle_tools.dart';

final _toolPath = join('.', '.dart_tool', 'jnigen');
const _builtJarPath = 'java/build/libs/ApiSummarizer.jar';
final _targetJarFile = join(_toolPath, 'ApiSummarizer.jar');

Future<Uri> _packageRoot() async {
  final pkg = await findPackageRoot('jnigen');
  if (pkg == null) {
    log.fatal('package jnigen not found!');
  }
  return pkg;
}

/// Builds the ApiSummarizer JAR using Gradle.
Future<void> buildApiSummarizer() async {
  final pkg = await _packageRoot();
  final gradleWrapper = await GradleTools.getGradleWExecutable();
  await Directory(_toolPath).create(recursive: true);
  final gradleArgs = [
    '-p',
    pkg.resolve('java/').toFilePath(),
    'buildFatJar', // from ktor plugin
    '-x', 'test', // ignore failing tests
    '-q' // quiet
  ];

  final gradleProc = await Process.run(gradleWrapper!.toFilePath(), gradleArgs,
      workingDirectory: _toolPath,
      runInShell: true,
      environment: jni_util.javaEnvironment);
  final exitCode = gradleProc.exitCode;
  if (exitCode == 0) {
    await _copyJar(File.fromUri(pkg.resolve(_builtJarPath)));
  } else {
    printError(gradleProc.stdout);
    printError(gradleProc.stderr);
    printError('gradle exited with $exitCode');
  }
}

Future<void> _copyJar(File sourceJar) async {
  await Directory(_toolPath).create(recursive: true);
  final targetJar = await sourceJar.copy(_targetJarFile);
  // File.copy doesn't preserve timestamps on every platform.
  await targetJar.setLastModified(await sourceJar.lastModified());
}

/// Builds the ApiSummarizer JAR if it has not been built or is stale.
Future<void> buildSummarizerIfNotExists({bool force = false}) async {
  // TODO(#43): This function cannot be invoked concurrently because 2 processes
  // will start building summarizer at once. Introduce a locking mechnanism so
  // that when one process is building summarizer JAR, other process waits using
  // exponential backoff.
  final pkg = await _packageRoot();
  final sourceJar = File.fromUri(pkg.resolve(_builtJarPath));
  final built = await sourceJar.stat();
  if (force) {
    log.info('Rebuilding ApiSummarizer component as requested.');
  } else if (built.type != FileSystemEntityType.file) {
    log.info('Building ApiSummarizer component. '
        'This might take some time. '
        'The build will be cached for subsequent runs.');
  } else if (await isPackageModifiedAfter('jnigen', built.modified, 'java/')) {
    log.info('Rebuilding ApiSummarizer component since sources '
        'have changed. This might take some time.');
  } else {
    final target = await File(_targetJarFile).stat();
    if (target.type != FileSystemEntityType.file ||
        target.modified != built.modified ||
        target.size != built.size) {
      log.info('Copying the existing ApiSummarizer.jar to the project.');
      await _copyJar(sourceJar);
    } else {
      log.info('ApiSummarizer.jar exists. Skipping build..');
    }
    return;
  }
  await buildApiSummarizer();
}
