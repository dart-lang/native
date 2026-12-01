// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';

import 'package:test/test.dart';

import 'test_util/test_util.dart';

void main() {
  run(testRunner: test);
}

void run({required TestRunnerCallback testRunner}) {
  testRunner(
    'on_device_jni_test.dart includes all test files',
    () {
      final testDirUri = Directory.current.uri.resolve('test/');
      final allTestFiles = <String>{
        for (final entity in Directory.fromUri(testDirUri)
            .listSync(recursive: true)
            .whereType<File>())
          if (entity.uri.path.startsWith(testDirUri.path) &&
              entity.uri.path.endsWith('_test.dart'))
            entity.uri.path.substring(testDirUri.path.length),
      };

      final onDeviceTestFile = File.fromUri(
        Directory.current.uri
            .resolve('example/integration_test/on_device_jni_test.dart'),
      );
      final source = onDeviceTestFile.readAsStringSync();

      final importRegex =
          RegExp(r"import\s+'\.\./\.\./test/([^']+)'\s+as\s+(\w+);");
      final importedAliases = <String, String>{};
      for (final match in importRegex.allMatches(source)) {
        final relPath = match.group(1)!;
        final alias = match.group(2)!;
        expect(
          importedAliases.containsKey(alias),
          isFalse,
          reason: 'Duplicate import alias "$alias" in on_device_jni_test.dart',
        );
        importedAliases[alias] = relPath;
      }

      final testSuitesMatch = RegExp(
        r'final\s+testSuites\s*=\s*\[([^\]]*)\];',
        dotAll: true,
      ).firstMatch(source);
      expect(
        testSuitesMatch,
        isNotNull,
        reason: 'Could not find `final testSuites = [...];` in '
            'on_device_jni_test.dart',
      );

      final runAliases = <String>{};
      for (final match
          in RegExp(r'(\w+)\.run\b').allMatches(testSuitesMatch!.group(1)!)) {
        final alias = match.group(1)!;
        expect(
          runAliases.add(alias),
          isTrue,
          reason: 'Duplicate `$alias.run` entry in testSuites of '
              'on_device_jni_test.dart',
        );
      }

      final importedAliasSet = importedAliases.keys.toSet();
      final unrunImports = importedAliasSet.difference(runAliases).toList()
        ..sort();
      final unimportedRuns = runAliases.difference(importedAliasSet).toList()
        ..sort();
      expect(
        unrunImports,
        isEmpty,
        reason: 'Imported in on_device_jni_test.dart but missing from '
            'testSuites: $unrunImports',
      );
      expect(
        unimportedRuns,
        isEmpty,
        reason: 'Listed in testSuites of on_device_jni_test.dart without '
            'matching ../../test/ import: $unimportedRuns',
      );

      final wiredTestFiles = importedAliases.values.toSet();
      final missing = allTestFiles.difference(wiredTestFiles).toList()..sort();
      final extra = wiredTestFiles.difference(allTestFiles).toList()..sort();
      expect(
        missing,
        isEmpty,
        reason: 'Test files missing from '
            'example/integration_test/on_device_jni_test.dart: $missing',
      );
      expect(
        extra,
        isEmpty,
        reason: 'Non-existent test files referenced in '
            'example/integration_test/on_device_jni_test.dart: $extra',
      );
    },
    skip: Platform.isAndroid,
  );
}
