// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:jnigen/src/util/find_package.dart';
import 'package:test/test.dart';

void main() {
  test('setup only invokes Gradle when the package JAR needs building',
      () async {
    final root = await Directory.systemTemp.createTemp('jnigen_setup_');
    addTearDown(() => root.delete(recursive: true));
    final package = root.uri.resolve('package/');
    final consumer = root.uri.resolve('consumer/');
    final build =
        File.fromUri(package.resolve('java/build/libs/ApiSummarizer.jar'));
    await build.parent.create(recursive: true);
    final script = File.fromUri(package.resolve('java/build.gradle.kts'));
    final java = File.fromUri(package.resolve('java/Main.java'));
    final oldInput = DateTime.utc(2000);
    for (final input in [java, script]) {
      await input.writeAsString('fixture');
      await input.setLastModified(oldInput);
    }

    // Keep the real setup CLI, but make it resolve its Gradle project in the
    // fixture. Each wrapper invocation records a call and copies the inputs.
    final config =
        File.fromUri(consumer.resolve('.dart_tool/package_config.json'));
    await config.parent.create(recursive: true);
    await config.writeAsString(jsonEncode({
      'configVersion': 2,
      'packages': [
        {'name': 'jnigen', 'rootUri': package.toString()}
      ],
    }));
    if (Platform.isWindows) {
      await File.fromUri(package.resolve('java/gradlew.bat')).writeAsString(
          '@echo off\r\necho build>>"%~2\\calls"\r\n'
          'type "%~2\\Main.java">"%~2\\build\\libs\\ApiSummarizer.jar"\r\n'
          'type "%~2\\build.gradle.kts">>"%~2\\build\\libs\\ApiSummarizer.jar"\r\n');
    } else {
      final wrapper = File.fromUri(package.resolve('java/gradlew'));
      await wrapper.writeAsString('#!/bin/sh\necho build >> "\$2/calls"\n'
          'cat "\$2/Main.java" "\$2/build.gradle.kts" > "\$2/build/libs/ApiSummarizer.jar"\n');
      expect((await Process.run('chmod', ['+x', wrapper.path])).exitCode, 0);
    }

    final tool = consumer.resolve('.dart_tool/jnigen/');
    final calls = File.fromUri(package.resolve('java/calls'));
    final copied = File.fromUri(tool.resolve('ApiSummarizer.jar'));
    final executable =
        (await findPackageRoot('jnigen'))!.resolve('bin/setup.dart');
    final testConfig = (await Isolate.packageConfig)!.toFilePath();
    Future<void> setup(int expectedCalls, {bool force = false}) async {
      final result = await Process.run(Platform.resolvedExecutable,
          ['--packages=$testConfig', executable.toFilePath(), if (force) '-f'],
          workingDirectory: consumer.toFilePath());
      expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
      expect(await calls.readAsLines(), hasLength(expectedCalls));
      final expected = await java.readAsString() + await script.readAsString();
      expect(await copied.readAsString(), expected);
      expect(await copied.readAsBytes(), await build.readAsBytes());
    }

    await setup(1); // cold
    await setup(1); // warm
    await copied.parent.delete(recursive: true);
    await setup(1); // missing consumer copy
    await copied.writeAsString('outdated contents');
    await setup(1); // stale consumer copy
    await setup(2, force: true);
    await setup(2);

    // Use distinct timestamps rather than depending on filesystem granularity.
    var count = 2;
    for (final input in [java, script]) {
      await build.setLastModified(DateTime.utc(2010));
      await copied.setLastModified(DateTime.utc(2010));
      await input.writeAsString('edited');
      await input.setLastModified(DateTime.utc(2020));
      await setup(++count);
      await setup(count);
      await input.setLastModified(oldInput);
    }
  }, timeout: const Timeout.factor(3));
}
