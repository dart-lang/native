// Copyright (c) 2023, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:convert';
import 'dart:io';

import 'package:code_assets/code_assets.dart';
import 'package:data_assets/data_assets.dart';
import 'package:file/local.dart';
import 'package:hooks_runner/hooks_runner.dart';
import 'package:hooks_runner/src/model/hook_result.dart';
import 'package:logging/logging.dart';
import 'package:test/test.dart';

import '../helpers.dart';
import 'helpers.dart';

const Timeout longTimeout = Timeout(Duration(minutes: 5));

void main() async {
  // Regression test for https://github.com/dart-lang/native/issues/3593.
  test('failed hook preserves UTF-8 output', timeout: longTimeout, () async {
    await inTempDir((tempUri) async {
      await copyTestProjects(targetUri: tempUri);
      final packageUri = tempUri.resolve('utf8_output/');
      await runPubGet(workingDirectory: packageUri, logger: logger);

      final logMessages = <String>[];
      final result = await build(
        packageUri,
        createCapturingLogger(logMessages, level: Level.ALL),
        dartExecutable,
        buildAssetTypes: [.code],
      );

      expect(result.isFailure, isTrue);
      expect(result.failure, HooksRunnerFailure.hookRun);
      final fullLog = logMessages.join('\n');
      expect(fullLog, contains('你好，native 😀'));
      expect(fullLog, contains('显示日志错误信息'));
      expect(fullLog, contains('Unhandled exception:'));
      expect(fullLog, contains('To reproduce run:'));

      // Before this fix, `dart run` corrupted the hook's UTF-8 output, while
      // running `dart hook.dill --config=input.json` directly displayed it
      // correctly. Verify that fixing the runner used by `dart run` preserves
      // the already-correct behavior of the direct invocation.
      final hookDirectory = Directory.fromUri(
        packageUri.resolve('.dart_tool/hooks_runner/utf8_output/'),
      );
      final inputFile = (await hookDirectory.list(recursive: true).toList())
          .whereType<File>()
          .singleWhere((file) => file.uri.pathSegments.last == 'input.json');
      final kernelFile = File.fromUri(
        inputFile.parent.uri.resolve('hook.dill'),
      );
      final packageConfig = packageUri.resolve(
        '.dart_tool/package_config.json',
      );
      final directResult = await Process.run(
        dartExecutable.toFilePath(),
        [
          '--packages=${packageConfig.toFilePath()}',
          kernelFile.path,
          '--config=${inputFile.path}',
        ],
        workingDirectory: packageUri.toFilePath(),
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      expect(directResult.exitCode, 255);
      expect((directResult.stdout as String).trim(), '你好，native 😀');
      expect(directResult.stderr, contains('显示日志错误信息'));
      expect(directResult.stderr, contains('Unhandled exception:'));
      final failureLog = logMessages.singleWhere(
        (message) => message.contains('To reproduce run:'),
      );
      expect(
        failureLog,
        contains(
          'build.dart returned with exit code: ${directResult.exitCode}.',
        ),
      );
      expect(
        failureLog,
        contains(
          'stderr:\n  ${directResult.stderr}\n'
          '  stdout:\n  ${directResult.stdout}',
        ),
      );
    });
  });

  test('break build', timeout: longTimeout, () async {
    await inTempDir((tempUri) async {
      await copyTestProjects(targetUri: tempUri);
      final packageUri = tempUri.resolve('native_add/');

      await runPubGet(workingDirectory: packageUri, logger: logger);

      {
        final result = (await build(
          packageUri,
          logger,
          dartExecutable,
          buildAssetTypes: [.code],
        )).success;
        expect(result.encodedAssets.length, 1);
        await expectSymbols(
          asset: CodeAsset.fromEncoded(result.encodedAssets.single),
          symbols: ['add'],
        );
        expect(
          result.dependencies,
          contains(packageUri.resolve('src/native_add.c')),
        );
      }

      await copyTestProjects(
        sourceUri: testDataUri.resolve('native_add_break_build/'),
        targetUri: packageUri,
      );

      {
        final logMessages = <String>[];
        final result = await build(
          packageUri,
          createCapturingLogger(logMessages, level: Level.SEVERE),
          dartExecutable,
          buildAssetTypes: [BuildAssetType.code],
        );
        final fullLog = logMessages.join('\n');
        expect(result.isFailure, isTrue);
        expect(result.failure, HooksRunnerFailure.hookRun);
        expect(fullLog, contains('To reproduce run:'));
        final reproCommand = fullLog
            .split('\n')
            .skipWhile((l) => !l.contains('To reproduce run:'))
            .skip(1)
            .first;
        final reproResult = await Process.run(
          reproCommand,
          [],
          runInShell: true,
        );
        expect(reproResult.exitCode, isNot(0));
      }

      await copyTestProjects(
        sourceUri: testDataUri.resolve('native_add_fix_build/'),
        targetUri: packageUri,
      );

      {
        final result = (await build(
          packageUri,
          logger,
          dartExecutable,
          buildAssetTypes: [.code],
        )).success;
        expect(result.encodedAssets.length, 1);
        await expectSymbols(
          asset: CodeAsset.fromEncoded(result.encodedAssets.single),
          symbols: ['add'],
        );
        expect(
          result.dependencies,
          contains(packageUri.resolve('src/native_add.c')),
        );
      }
    });
  });

  test(
    'do not build dependees after build failure',
    timeout: longTimeout,
    () async {
      await inTempDir((tempUri) async {
        await copyTestProjects(targetUri: tempUri);
        final packageUri = tempUri.resolve('depend_on_fail_build_app/');

        await runPubGet(workingDirectory: packageUri, logger: logger);

        final logMessages = <String>[];
        await build(
          packageUri,
          logger,
          capturedLogs: logMessages,
          dartExecutable,
          buildAssetTypes: [.code],
        );
        Matcher stringContainsBuildHookCompilation(String packageName) =>
            stringContainsInOrder([
              'Running',
              'hook.dill',
              '$packageName${Platform.pathSeparator}'
                  'hook${Platform.pathSeparator}build.dart',
            ]);
        expect(
          logMessages.join('\n'),
          stringContainsBuildHookCompilation('fail_build'),
        );
        expect(
          logMessages.join('\n'),
          isNot(stringContainsBuildHookCompilation('depends_on_fail_build')),
        );
      });
    },
  );

  test('infra error', timeout: longTimeout, () async {
    await inTempDir((tempUri) async {
      await copyTestProjects(targetUri: tempUri);
      final packageUri = tempUri.resolve('infra_failure/');

      await runPubGet(workingDirectory: packageUri, logger: logger);

      final result = await build(
        packageUri,
        logger,
        dartExecutable,
        buildAssetTypes: [BuildAssetType.code],
      );
      expect(result.isFailure, isTrue);
      expect(result.failure, HooksRunnerFailure.infra);
    });
  });

  Future<void> expectInfraFailure({
    required List<String> expectedLogSubstrings,
    required _LockTestingIOOverrides overrides,
    Duration? singleHookTimeout,
  }) async {
    await inTempDir((tempUri) async {
      await copyTestProjects(targetUri: tempUri);
      final packageUri = tempUri.resolve('simple_link/');
      await runPubGet(workingDirectory: packageUri, logger: logger);

      final packageLayout = await PackageLayout.fromWorkingDirectory(
        const LocalFileSystem(),
        packageUri,
      );
      final logMessages = <String>[];
      final testLogger = createCapturingLogger(
        logMessages,
        level: Level.SEVERE,
      );
      final runner = NativeAssetsBuildRunner(
        logger: testLogger,
        dartExecutable: dartExecutable,
        fileSystem: const LocalFileSystem(),
        packageLayout: packageLayout,
        singleHookTimeout: singleHookTimeout,
      );

      await IOOverrides.runWithIOOverrides(() async {
        final buildResult = await runner.build(
          extensions: [DataAssetsExtension()],
          linkingEnabled: true,
          runPackageName: 'simple_link',
          includeDevDependencies: false,
        );
        expect(buildResult.isFailure, isTrue);
        expect(buildResult.failure, HooksRunnerFailure.infra);
        expect(logMessages, hasLength(1));
        for (final substring in expectedLogSubstrings) {
          expect(logMessages.single, contains(substring));
        }

        logMessages.clear();
        final linkResult = await runner.link(
          extensions: [DataAssetsExtension()],
          buildResult: HookResult(),
          runPackageName: 'simple_link',
          includeDevDependencies: false,
        );
        expect(linkResult.isFailure, isTrue);
        expect(linkResult.failure, HooksRunnerFailure.infra);
        expect(logMessages, hasLength(1));
        for (final substring in expectedLogSubstrings) {
          expect(logMessages.single, contains(substring));
        }
      }, overrides);
    });
  }

  test(
    'directory lock timeout returns HooksRunnerFailure.infra',
    timeout: longTimeout,
    () => expectInfraFailure(
      overrides: _LockTestingIOOverrides(
        errorToThrowOnLock: const FileSystemException('lock contention'),
      ),
      expectedLogSubstrings: const [
        'Building assets for package:simple_link failed.',
        'Could not acquire the lock to',
      ],
      singleHookTimeout: const Duration(milliseconds: 60),
    ),
  );

  test(
    'unsupported file system lock returns HooksRunnerFailure.infra',
    timeout: longTimeout,
    () {
      const posixEinval = 22;
      return expectInfraFailure(
        overrides: _LockTestingIOOverrides(
          errorToThrowOnLock: const FileSystemException(
            'lock failed',
            '',
            OSError('Invalid argument', posixEinval),
          ),
        ),
        expectedLogSubstrings: const [
          'Building assets for package:simple_link failed.',
          'The file system containing this project does not appear to '
              'support file locking',
        ],
      );
    },
  );

  test(
    'lock file open failure returns HooksRunnerFailure.infra',
    timeout: longTimeout,
    () => expectInfraFailure(
      overrides: _LockTestingIOOverrides(
        errorToThrowOnOpen: const FileSystemException('cannot open lock'),
      ),
      expectedLogSubstrings: const [
        'Building assets for package:simple_link failed.',
        'cannot open lock',
      ],
    ),
  );

  test(
    'file system error inside locked hook callback returns '
    'HooksRunnerFailure.infra',
    timeout: longTimeout,
    () => expectInfraFailure(
      overrides: _LockTestingIOOverrides(
        errorToThrowOnExists: const FileSystemException(
          'simulated callback fs error',
        ),
        pathSuffix: 'hook.dependencies_hash_file.json',
      ),
      expectedLogSubstrings: const [
        'Building assets for package:simple_link failed.',
        'simulated callback fs error',
      ],
    ),
  );
}

final class _LockTestingIOOverrides extends IOOverrides {
  _LockTestingIOOverrides({
    this.errorToThrowOnExists,
    this.errorToThrowOnLock,
    this.errorToThrowOnOpen,
    this.pathSuffix = '.lock',
  });

  final FileSystemException? errorToThrowOnExists;
  final FileSystemException? errorToThrowOnLock;
  final FileSystemException? errorToThrowOnOpen;
  final String pathSuffix;

  @override
  File createFile(String path) => path.endsWith(pathSuffix)
      ? _LockTestingFile(this, super.createFile(path))
      : super.createFile(path);
}

class _LockTestingFile implements File {
  _LockTestingFile(this._overrides, this._delegate);

  final _LockTestingIOOverrides _overrides;
  final File _delegate;

  @override
  String get path => _delegate.path;

  @override
  Uri get uri => _delegate.uri;

  @override
  Future<bool> exists() async {
    if (_overrides.errorToThrowOnExists case final error?) {
      throw error;
    }
    return _delegate.exists();
  }

  @override
  Future<File> create({bool recursive = false, bool exclusive = false}) async {
    await _delegate.create(recursive: recursive, exclusive: exclusive);
    return this;
  }

  @override
  Future<RandomAccessFile> open({FileMode mode = FileMode.read}) async {
    if (_overrides.errorToThrowOnOpen case final error?) {
      throw error;
    }
    return _LockTestingRandomAccessFile(
      _overrides,
      await _delegate.open(mode: mode),
    );
  }

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _LockTestingRandomAccessFile implements RandomAccessFile {
  _LockTestingRandomAccessFile(this._overrides, this._delegate);

  final _LockTestingIOOverrides _overrides;
  final RandomAccessFile _delegate;

  @override
  Future<RandomAccessFile> lock([
    FileLock mode = FileLock.exclusive,
    int start = 0,
    int end = -1,
  ]) async {
    if (_overrides.errorToThrowOnLock case final error?) {
      throw error;
    }
    await _delegate.lock(mode, start, end);
    return this;
  }

  @override
  Future<RandomAccessFile> unlock([int start = 0, int end = -1]) =>
      _delegate.unlock(start, end);

  @override
  Future<RandomAccessFile> writeString(
    String string, {
    Encoding encoding = utf8,
  }) => _delegate.writeString(string, encoding: encoding);

  @override
  Future<void> close() => _delegate.close();

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
