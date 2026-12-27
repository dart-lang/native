// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:async';
import 'dart:convert';
import 'dart:developer';
import 'dart:io';

import 'package:file/local.dart';
import 'package:hooks_runner/src/build_runner/failure.dart';
import 'package:hooks_runner/src/build_runner/hook_compiler.dart';
import 'package:test/test.dart';

import '../helpers.dart';

void main() {
  const fileSystem = LocalFileSystem();
  final dartExecutable = Uri.file(Platform.resolvedExecutable);

  Future<
    ({
      HookCompiler compiler,
      Uri buildDirUri,
      Uri scriptUri,
      File kernelFile,
      File depFile,
      File hashFile,
    })
  >
  setUpCompilerFixture(String initialSource) async {
    final tempDir = await tempDirForTest();
    final packageConfigUri = tempDir.resolve('.dart_tool/package_config.json');
    final packageConfigFile = File.fromUri(packageConfigUri);
    await packageConfigFile.create(recursive: true);
    await packageConfigFile.writeAsString(
      jsonEncode({
        'configVersion': 2,
        'packages': [
          {'name': 'my_pkg', 'rootUri': '../', 'packageUri': 'lib/'},
        ],
      }),
    );

    final scriptUri = tempDir.resolve('hook/doctor.dart');
    final scriptFile = File.fromUri(scriptUri);
    await scriptFile.create(recursive: true);
    await scriptFile.writeAsString(initialSource);

    final pastTime = DateTime.now().subtract(const Duration(seconds: 5));
    await packageConfigFile.setLastModified(pastTime);
    await scriptFile.setLastModified(pastTime);

    final buildDirUri = tempDir.resolve('.dart_tool/hooks_runner/my_pkg/');
    await Directory.fromUri(buildDirUri).create(recursive: true);

    return (
      compiler: HookCompiler(
        dartExecutable: dartExecutable,
        packageConfigUri: packageConfigUri,
        logger: logger,
      ),
      buildDirUri: buildDirUri,
      scriptUri: scriptUri,
      kernelFile: File.fromUri(buildDirUri.resolve('hook.dill')),
      depFile: File.fromUri(buildDirUri.resolve('hook.dill.d')),
      hashFile: File.fromUri(
        buildDirUri.resolve('hook.dependencies_hash_file.json'),
      ),
    );
  }

  test('uses cache and recompiles when kernelFile is missing', () async {
    final fixture = await setUpCompilerFixture('void main() {}\n');

    final first = await fixture.compiler.compileHookForPackageCached(
      fileSystem: fileSystem,
      packageName: 'my_pkg',
      buildDirUri: fixture.buildDirUri,
      scriptUri: fixture.scriptUri,
      task: TimelineTask(),
    );
    expect(first.isSuccess, isTrue);
    expect(first.success.$3, isTrue);
    expect(await fixture.kernelFile.exists(), isTrue);
    expect(await fixture.hashFile.exists(), isTrue);

    final second = await fixture.compiler.compileHookForPackageCached(
      fileSystem: fileSystem,
      packageName: 'my_pkg',
      buildDirUri: fixture.buildDirUri,
      scriptUri: fixture.scriptUri,
      task: TimelineTask(),
    );
    expect(second.isSuccess, isTrue);
    expect(second.success.$3, isFalse);

    // Deleting hook.dill while leaving hook.dependencies_hash_file.json must
    // still trigger recompilation instead of returning a missing kernel file.
    await fixture.kernelFile.delete();
    expect(await fixture.hashFile.exists(), isTrue);

    final third = await fixture.compiler.compileHookForPackageCached(
      fileSystem: fileSystem,
      packageName: 'my_pkg',
      buildDirUri: fixture.buildDirUri,
      scriptUri: fixture.scriptUri,
      task: TimelineTask(),
    );
    expect(third.isSuccess, isTrue);
    expect(third.success.$3, isTrue);
    expect(await fixture.kernelFile.exists(), isTrue);
  });

  test(
    'invalidates cache on recompile timeout so reverting still recompiles',
    () async {
      const originalSource = 'void main() {}\n';
      final fixture = await setUpCompilerFixture(originalSource);
      final scriptFile = File.fromUri(fixture.scriptUri);
      final originalMtime = await scriptFile.lastModified();

      final first = await fixture.compiler.compileHookForPackageCached(
        fileSystem: fileSystem,
        packageName: 'my_pkg',
        buildDirUri: fixture.buildDirUri,
        scriptUri: fixture.scriptUri,
        task: TimelineTask(),
      );
      expect(first.isSuccess, isTrue);
      expect(first.success.$3, isTrue);

      // Modify the hook so recompilation is triggered, then time out.
      await scriptFile.writeAsString('void main() { print(1); }\n');
      await expectLater(
        fixture.compiler.compileHookForPackageCached(
          fileSystem: fileSystem,
          packageName: 'my_pkg',
          buildDirUri: fixture.buildDirUri,
          scriptUri: fixture.scriptUri,
          task: TimelineTask(),
          timeout: Duration.zero,
        ),
        throwsA(isA<TimeoutException>()),
      );

      expect(await fixture.hashFile.exists(), isFalse);
      expect(await fixture.kernelFile.exists(), isFalse);
      expect(await fixture.depFile.exists(), isFalse);

      // Even if a partial/corrupt kernel file remained on disk (e.g. if delete
      // failed on Windows) and the source was reverted to its original content
      // and timestamp, the deleted hash file forces a clean recompile.
      await fixture.kernelFile.writeAsString('corrupt');
      await scriptFile.writeAsString(originalSource);
      await scriptFile.setLastModified(originalMtime);

      final afterRevert = await fixture.compiler.compileHookForPackageCached(
        fileSystem: fileSystem,
        packageName: 'my_pkg',
        buildDirUri: fixture.buildDirUri,
        scriptUri: fixture.scriptUri,
        task: TimelineTask(),
      );
      expect(afterRevert.isSuccess, isTrue);
      expect(afterRevert.success.$3, isTrue);
      expect(await fixture.kernelFile.exists(), isTrue);
      expect(
        await fixture.kernelFile.readAsBytes(),
        isNot(utf8.encode('corrupt')),
      );
    },
  );

  test(
    'invalidates cache on compile failure so reverting still recompiles',
    () async {
      const originalSource = 'void main() {}\n';
      final fixture = await setUpCompilerFixture(originalSource);
      final scriptFile = File.fromUri(fixture.scriptUri);
      final originalMtime = await scriptFile.lastModified();

      final first = await fixture.compiler.compileHookForPackageCached(
        fileSystem: fileSystem,
        packageName: 'my_pkg',
        buildDirUri: fixture.buildDirUri,
        scriptUri: fixture.scriptUri,
        task: TimelineTask(),
      );
      expect(first.isSuccess, isTrue);

      // Break compilation and verify the stale hash and kernel are cleared.
      await scriptFile.writeAsString('void main() { syntax error\n');
      final failed = await fixture.compiler.compileHookForPackageCached(
        fileSystem: fileSystem,
        packageName: 'my_pkg',
        buildDirUri: fixture.buildDirUri,
        scriptUri: fixture.scriptUri,
        task: TimelineTask(),
      );
      expect(failed.isFailure, isTrue);
      expect(failed.failure, HooksRunnerFailure.hookRun);
      expect(await fixture.hashFile.exists(), isFalse);
      expect(await fixture.kernelFile.exists(), isFalse);

      // Reverting back to the original content and timestamp must recompile.
      await scriptFile.writeAsString(originalSource);
      await scriptFile.setLastModified(originalMtime);

      final afterRevert = await fixture.compiler.compileHookForPackageCached(
        fileSystem: fileSystem,
        packageName: 'my_pkg',
        buildDirUri: fixture.buildDirUri,
        scriptUri: fixture.scriptUri,
        task: TimelineTask(),
      );
      expect(afterRevert.isSuccess, isTrue);
      expect(afterRevert.success.$3, isTrue);
      expect(await fixture.kernelFile.exists(), isTrue);
    },
  );
}
