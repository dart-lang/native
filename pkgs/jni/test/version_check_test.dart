// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';

import 'package:jni/_internal.dart';
import 'package:test/test.dart';

import 'test_util/test_util.dart';

void main() {
  run(testRunner: test);
}

void run({required TestRunnerCallback testRunner}) {
  testRunner('JniVersionCheck runtime assert', () {
    // We use a local constructor tear-off to prevent it being const-folded.
    // ignore: prefer_final_locals
    var check = JniVersionCheck.new;
    expect(
        () => check(JniVersionCheck.actualMajorVersion,
            JniVersionCheck.actualMinorVersion),
        returnsNormally);

    if (assertsEnabled) {
      // Major version mismatch always fails.
      expect(() => check(0, 0), throwsA(isA<AssertionError>()));
      expect(() => check(1234, 0), throwsA(isA<AssertionError>()));

      // Minor version mismatch fails only if the required version is newer.
      expect(
          () => check(JniVersionCheck.actualMajorVersion, 0), returnsNormally);
      expect(() => check(JniVersionCheck.actualMajorVersion, 1234),
          throwsA(isA<AssertionError>()));
    } else {
      expect(() => check(0, 0), returnsNormally);
      expect(() => check(1234, 0), returnsNormally);
      expect(
          () => check(JniVersionCheck.actualMajorVersion, 0), returnsNormally);
      expect(() => check(JniVersionCheck.actualMajorVersion, 1234),
          returnsNormally);
    }
  });

  group('JniVersionCheck compile-time assert', () {
    void testAnalyze(String fileName, {required bool shouldPass}) {
      testRunner(
        'dart analyze $fileName',
        () {
          final filePath = Directory.current.uri
              .resolve('test/version_check/$fileName')
              .toFilePath();
          final result = Process.runSync('dart', ['analyze', filePath]);

          final stdout = result.stdout.toString();
          if (shouldPass) {
            expect(result.exitCode, 0, reason: stdout);
          } else {
            expect(result.exitCode, isNot(0));
            expect(
                stdout, contains('The generated bindings expect package:jni'));
          }
        },
        skip: Platform.isAndroid,
      );
    }

    testAnalyze('pass.dart', shouldPass: true);
    testAnalyze('fail_major.dart', shouldPass: false);
    testAnalyze('fail_minor.dart', shouldPass: false);
  });

  testRunner(
    'JniVersionCheck constants match pubspec',
    () {
      final pubspecFile = File('pubspec.yaml');
      final pubspecContent = pubspecFile.readAsStringSync();
      final versionRegex =
          RegExp(r'^version:\s+(\d+)\.(\d+)\.\d+', multiLine: true);
      final match = versionRegex.firstMatch(pubspecContent);
      expect(match, isNotNull);
      final major = int.parse(match!.group(1)!);
      final minor = int.parse(match.group(2)!);

      expect(JniVersionCheck.actualMajorVersion, major);
      expect(JniVersionCheck.actualMinorVersion, minor);
    },
    skip: Platform.isAndroid,
  );
}
