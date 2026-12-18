// Copyright (c) 2022, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';
import 'dart:isolate';

import 'package:cli_util/cli_util.dart';
import 'package:jni_util/jni_util.dart';
import 'package:path/path.dart';
import 'package:yaml/yaml.dart';

import '../logging/logging.dart';

class _AndroidToolsException implements Exception {
  _AndroidToolsException(this.message);

  /// Error message describing the failure.
  String message;

  @override
  String toString() => message;
}

/// Exception thrown when the Android SDK cannot be found.
class SdkNotFoundException extends _AndroidToolsException {
  SdkNotFoundException(super.message);
}

/// Exception thrown when a Gradle operation fails.
class GradleException extends _AndroidToolsException {
  GradleException(super.message);
}

/// Utilities for locating Android SDK components and running Gradle stubs.
class AndroidSdkTools {
  /// Returns the Android SDK root directory from the `ANDROID_HOME` environment
  /// variable or, if that is not set, the deprecated `ANDROID_SDK_ROOT`.
  ///
  /// Returns `null` if neither is set.
  static Uri? findAndroidSdkRoot([Map<String, String>? environment]) {
    environment ??= Platform.environment;
    for (final name in const ['ANDROID_HOME', 'ANDROID_SDK_ROOT']) {
      final value = environment[name];
      if (value != null && value.isNotEmpty) return Uri.directory(value);
    }
    return null;
  }

  /// Like [findAndroidSdkRoot], but throws an [SdkNotFoundException] if the
  /// Android SDK is not found.
  static Uri getAndroidSdkRoot([Map<String, String>? environment]) =>
      findAndroidSdkRoot(environment) ??
      (throw SdkNotFoundException('Android SDK not found. Please set the '
          'ANDROID_HOME environment variable or specify the SDK root in the '
          'JNIgen config.'));

  static Future<String?> _getVersionDir(
      String relative, Uri sdkRoot, List<int> versionOrder) async {
    final parent = join(sdkRoot.toFilePath(), relative);
    for (var version in versionOrder) {
      final dir = Directory(join(parent, 'android-$version'));
      if (await dir.exists()) {
        return dir.path;
      }
    }
    return null;
  }

  static Future<Uri?> _getFile(
      Uri sdkRoot, String relative, List<int> versionOrder, String file) async {
    final platform = await _getVersionDir(relative, sdkRoot, versionOrder);
    if (platform == null) return null;
    final filePath = join(platform, file);
    if (await File(filePath).exists()) {
      log.info('Found $filePath');
      return Uri.file(filePath);
    }
    return null;
  }

  /// Finds the path to `android.jar` in [sdkRoot] according to [versionOrder].
  static Future<Uri?> getAndroidJarPath(
          {required Uri sdkRoot, required List<int> versionOrder}) async =>
      await _getFile(sdkRoot, 'platforms', versionOrder, 'android.jar');

  // Keep task names in sync with android_gradle_init.gradle.
  static const _gradleGetClasspathTaskName =
      '_jnigenGetReleaseCompileClasspath';
  static const _gradleGetSourcesTaskName = '_jnigenGetSources';
  static final _gradleInitScriptUri =
      Uri.parse('package:jnigen/src/tools/android_gradle_init.gradle');

  /// Get release compile classpath used by Gradle for android build.
  ///
  /// This function invokes Gradle with an `--init-script` that lists all
  /// dependency paths for the release variant without modifying the project's
  /// Gradle files.
  /// This function fails if no gradle build is attempted before.
  ///
  /// If current project is not directly buildable by gradle, eg: a plugin,
  /// a relative path to other project can be specified using [androidProject].
  static List<String> getGradleClasspaths({Uri? androidProject}) =>
      _runGradleStub(
        isSource: false,
        androidProject: androidProject,
      );

  /// Get source paths for all gradle dependencies.
  ///
  /// This function invokes Gradle with an `--init-script` that lists all
  /// source dependency paths for the release variant without modifying the
  /// project's Gradle files.
  /// This function fails if no gradle build is attempted before.
  static List<String> getGradleSources({Uri? androidProject}) => _runGradleStub(
        isSource: true,
        androidProject: androidProject,
      );

  static String _inAndroidProject(String androidProject) =>
      (androidProject == '') ? '' : ' in $androidProject';

  static String _resolveGradleInitScriptPath() {
    final resolved = Isolate.resolvePackageUriSync(_gradleInitScriptUri);
    if (resolved == null) {
      throw StateError(
        'Could not locate JNIgen Gradle init script ($_gradleInitScriptUri). '
        'JNIgen must be run from source (e.g. `dart run jnigen`).',
      );
    }
    return resolved.toFilePath();
  }

  static List<String> _runGradleStub({
    required bool isSource,
    Uri? androidProject,
  }) {
    final stubName =
        isSource ? _gradleGetSourcesTaskName : _gradleGetClasspathTaskName;
    log.info('trying to obtain gradle dependencies [$stubName]...');
    final androidProjectUri = androidProject ?? Uri.directory('.');
    final androidProjectPath = androidProjectUri.toFilePath();

    if (_isFlutterProject(androidProjectPath)) {
      _runFlutterConfigOnly(androidProjectPath);
    }

    final android = join(androidProjectPath, 'android');
    final initScriptPath = _resolveGradleInitScriptPath();
    final gradleCommand = Platform.isWindows ? '.\\gradlew.bat' : './gradlew';
    log.info('Running gradle wrapper...');
    final ProcessResult procRes;
    try {
      procRes = Process.runSync(
        gradleCommand,
        ['-q', '--init-script', initScriptPath, ':$stubName'],
        workingDirectory: android,
        runInShell: Platform.isWindows,
        environment: javaEnvironment,
      );
    } on ProcessException catch (e) {
      throw _gradleExecutionFailed(androidProjectPath, e);
    }
    if (procRes.exitCode != 0) {
      throw _gradleExecutionFailed(androidProjectPath, procRes.stderr);
    }
    // Record both stdout and stderr of gradle.
    final output = procRes.stdout as String;
    log.writeSectionToFile('Gradle logs ($stubName)', procRes.stderr);
    log.writeSectionToFile('Gradle output ($stubName)', output);
    if (output.isEmpty) {
      printError(procRes.stderr);
      throw Exception('Gradle stub exited without output.');
    }
    final paths = output.trim().split(Platform.isWindows ? '\r\n' : '\n');
    log.fine('Found ${paths.length} entries');
    return paths;
  }

  static GradleException _gradleExecutionFailed(
    String androidProjectPath,
    Object? gradleOutput,
  ) {
    final inAndroidProject = _inAndroidProject(androidProjectPath);
    return GradleException('''\n\nGradle execution failed.

1. The most likely cause is that the Flutter metadata files are not yet cached.

Run `flutter pub get`$inAndroidProject and try again.

2. If the Gradle output says "./gradlew: not found" or
  "No such file or directory", the Flutter Gradle wrapper script is missing.

Run `flutter build apk --config-only`$inAndroidProject and try again.

This is commonly seen in a fresh clone of a git repo. You can also consider
adjusting your .gitignore rules to check these files in to your git repo.

3. If the Gradle output includes text like this:

* What went wrong:
Execution failed for task ':gradle:compileGroovy'.
> BUG! exception in phase 'semantic analysis' ...  Unsupported class file major version

Then the JDK versions used by JNIgen and Flutter are not compatible. Try
changing the default JDK version e.g. with `export JAVA_VERSION=$minJavaVersion`
on macOS and `sudo update-alternatives --config java` on Ubuntu.

GRADLE OUTPUT:
--------------------------------------------------------------------------------

$gradleOutput

--------------------------------------------------------------------------------
''');
  }

  static bool _isFlutterProject(String projectPath) {
    try {
      final pubspecFile = File(join(projectPath, 'pubspec.yaml'));
      final pubspec = loadYaml(pubspecFile.readAsStringSync());
      return pubspec is Map && pubspec.containsKey('flutter');
    } catch (e) {
      return false;
    }
  }

  static void _runFlutterConfigOnly(String androidProject) {
    final inAndroidProject = _inAndroidProject(androidProject);
    final flutter = flutterExecutable ?? 'flutter';
    log.info('Running "$flutter build apk --config-only"$inAndroidProject...');
    var success = false;
    try {
      final result = Process.runSync(
        flutter,
        ['build', 'apk', '--config-only'],
        workingDirectory: androidProject,
        runInShell: Platform.isWindows,
        environment: javaEnvironment,
      );
      if (result.exitCode == 0) {
        success = true;
      } else {
        log.warning(result.stderr);
      }
    } catch (e) {
      log.warning('Error: $e');
    }

    if (!success) {
      log.warning(
        'Flutter configuration failed. Failure may be legitimate if this '
        'project uses a non-standard structure, so attempting to continue '
        'with JNIgen anyway...',
      );
    }
  }
}
