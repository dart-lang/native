// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';

import 'package:jnigen/src/config/config.dart';
import 'package:jnigen/src/tools/android_sdk_tools.dart';
import 'package:path/path.dart' hide equals;
import 'package:test/test.dart';

void _writeFakeGradlew(Directory androidDir, {required int exitCode}) {
  if (Platform.isWindows) {
    final script = File(join(androidDir.path, 'gradlew.bat'));
    if (exitCode == 0) {
      script.writeAsStringSync(
        '@echo off\r\n'
        ':loop\r\n'
        'if "%~1"=="" goto :eof\r\n'
        'echo %~1\r\n'
        'shift\r\n'
        'goto :loop\r\n',
      );
    } else {
      script.writeAsStringSync(
        '@echo off\r\n'
        'echo fake gradle error 1>&2\r\n'
        'exit /b $exitCode\r\n',
      );
    }
  } else {
    final script = File(join(androidDir.path, 'gradlew'));
    if (exitCode == 0) {
      script.writeAsStringSync(
        '#!/bin/sh\n'
        'for arg in "\$@"; do\n'
        '  printf "%s\\n" "\$arg"\n'
        'done\n',
      );
    } else {
      script.writeAsStringSync(
        '#!/bin/sh\n'
        'echo "fake gradle error" >&2\n'
        'exit $exitCode\n',
      );
    }
    final chmod = Process.runSync('chmod', ['+x', script.path]);
    expect(chmod.exitCode, equals(0));
  }
}

void main() {
  late Directory tempDir;
  late Directory androidDir;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('android_sdk_tools_test_');
    androidDir = Directory(join(tempDir.path, 'android'))..createSync();
  });

  tearDown(() {
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  test('getGradleClasspaths uses --init-script without modifying build.gradle',
      () {
    _writeFakeGradlew(androidDir, exitCode: 0);
    final buildGradle = File(join(androidDir.path, 'build.gradle'))
      ..writeAsStringSync('// original build.gradle\n');
    final originalModified = buildGradle.lastModifiedSync();

    final args = AndroidSdkTools.getGradleClasspaths(
      androidProject: tempDir.uri,
    );

    expect(args.length, equals(4));
    expect(args[0], equals('-q'));
    expect(args[1], equals('--init-script'));
    expect(basename(args[2]), equals('android_gradle_init.gradle'));
    expect(File(args[2]).existsSync(), isTrue);
    expect(args[3], equals(':_jnigenGetReleaseCompileClasspath'));

    expect(
        buildGradle.readAsStringSync(), equals('// original build.gradle\n'));
    expect(buildGradle.lastModifiedSync(), equals(originalModified));
    expect(File('${buildGradle.path}.old').existsSync(), isFalse);
  });

  test('getGradleSources uses --init-script without modifying build.gradle.kts',
      () {
    _writeFakeGradlew(androidDir, exitCode: 0);
    final appDir = Directory(join(androidDir.path, 'app'))..createSync();
    final buildGradleKts = File(join(appDir.path, 'build.gradle.kts'))
      ..writeAsStringSync('// original build.gradle.kts\n');
    final originalModified = buildGradleKts.lastModifiedSync();

    final args = AndroidSdkTools.getGradleSources(
      androidProject: tempDir.uri,
    );

    expect(args.length, equals(4));
    expect(args[0], equals('-q'));
    expect(args[1], equals('--init-script'));
    expect(basename(args[2]), equals('android_gradle_init.gradle'));
    expect(File(args[2]).existsSync(), isTrue);
    expect(args[3], equals(':_jnigenGetSources'));

    expect(
      buildGradleKts.readAsStringSync(),
      equals('// original build.gradle.kts\n'),
    );
    expect(buildGradleKts.lastModifiedSync(), equals(originalModified));
    expect(File('${buildGradleKts.path}.old').existsSync(), isFalse);
  });

  test('throws GradleException when gradlew exits with non-zero status', () {
    _writeFakeGradlew(androidDir, exitCode: 1);

    expect(
      () => AndroidSdkTools.getGradleClasspaths(androidProject: tempDir.uri),
      throwsA(
        isA<GradleException>().having(
          (e) => e.message,
          'message',
          contains('fake gradle error'),
        ),
      ),
    );
  });

  test('throws GradleException when gradlew is missing', () {
    expect(
      () => AndroidSdkTools.getGradleClasspaths(androidProject: tempDir.uri),
      throwsA(isA<GradleException>()),
    );
  });

  group('Android SDK root', () {
    test('is not required by AndroidSdk when versions are given', () {
      final androidSdk = AndroidSdk(versions: [35]);
      expect(androidSdk.sdkRoot, isNull);
    });

    test('is found using ANDROID_HOME', () {
      expect(AndroidSdkTools.getAndroidSdkRoot({'ANDROID_HOME': 'home'}),
          Uri.directory('home'));
    });

    test('falls back to ANDROID_SDK_ROOT', () {
      expect(AndroidSdkTools.getAndroidSdkRoot({'ANDROID_SDK_ROOT': 'root'}),
          Uri.directory('root'));
      expect(
          AndroidSdkTools.getAndroidSdkRoot(
              {'ANDROID_HOME': '', 'ANDROID_SDK_ROOT': 'root'}),
          Uri.directory('root'));
    });

    test('prefers ANDROID_HOME over ANDROID_SDK_ROOT', () {
      expect(
          AndroidSdkTools.getAndroidSdkRoot(
              {'ANDROID_HOME': 'home', 'ANDROID_SDK_ROOT': 'root'}),
          Uri.directory('home'));
    });

    test('throws SdkNotFoundException when neither variable is set', () {
      expect(() => AndroidSdkTools.getAndroidSdkRoot({}),
          throwsA(isA<SdkNotFoundException>()));
    });
  });
}
