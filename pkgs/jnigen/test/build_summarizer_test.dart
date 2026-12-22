// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';
import 'dart:isolate';

import 'package:jnigen/src/util/find_package.dart';
import 'package:test/test.dart';

void main() {
  test('changes to Gradle build scripts invalidate the summarizer', () {
    expect(isAllowedSourceFile(File('build.gradle.kts')), isTrue);
  });

  test('setup reuses the summarizer when run from a consumer directory',
      () async {
    final consumer = await Directory.systemTemp.createTemp('jnigen_consumer_');
    addTearDown(() => consumer.delete(recursive: true));
    final package = (await findPackageRoot('jnigen'))!;
    final config = (await Isolate.packageConfig)!;
    Future<ProcessResult> setup() => Process.run(
          Platform.resolvedExecutable,
          [
            '--packages=${config.toFilePath()}',
            package.resolve('bin/setup.dart').toFilePath()
          ],
          workingDirectory: consumer.path,
        );

    final first = await setup();
    expect(first.exitCode, 0, reason: '${first.stdout}\n${first.stderr}');
    final jar = File.fromUri(
        consumer.uri.resolve('.dart_tool/jnigen/ApiSummarizer.jar'));
    expect(await jar.length(), greaterThan(0));

    final second = await setup();
    expect(second.exitCode, 0, reason: '${second.stdout}\n${second.stderr}');
    expect(second.stderr, contains('Skipping build'));
  }, timeout: const Timeout(Duration(minutes: 3)));
}
