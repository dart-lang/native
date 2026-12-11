// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';

import 'package:file/local.dart';
import 'package:hooks_runner/src/build_runner/hook_io.dart';
import 'package:logging/logging.dart';
import 'package:test/test.dart';

import '../helpers.dart';

void main() {
  test(
    'withFileStreamingLogger preserves order and flushes on return',
    () async {
      await inTempDir((tempUri) async {
        const fileSystem = LocalFileSystem();
        final forwarded = <(Level, String)>[];
        final parentLogger = Logger.detached('')
          ..level = Level.ALL
          ..onRecord.listen((r) => forwarded.add((r.level, r.message)));

        const lineCount = 200;
        final value = await withFileStreamingLogger(
          fileSystemUntraced: fileSystem,
          logger: parentLogger,
          buildDirUri: tempUri,
          action: (wrappedLogger) async {
            for (var i = 0; i < lineCount; i++) {
              wrappedLogger.info('out-$i');
              wrappedLogger.severe('err-$i');
            }
            return 'done';
          },
        );

        expect(value, 'done');
        expect(forwarded.length, lineCount * 2);

        final stdoutLines = File.fromUri(
          tempUri.resolve('stdout.txt'),
        ).readAsLinesSync();
        final stderrLines = File.fromUri(
          tempUri.resolve('stderr.txt'),
        ).readAsLinesSync();
        expect(stdoutLines, [for (var i = 0; i < lineCount; i++) 'out-$i']);
        expect(stderrLines, [for (var i = 0; i < lineCount; i++) 'err-$i']);
      });
    },
  );

  test('withFileStreamingLogger truncates existing files when empty', () async {
    await inTempDir((tempUri) async {
      const fileSystem = LocalFileSystem();
      final stdoutFile = File.fromUri(tempUri.resolve('stdout.txt'))
        ..writeAsStringSync('stale stdout');
      final stderrFile = File.fromUri(tempUri.resolve('stderr.txt'))
        ..writeAsStringSync('stale stderr');

      await withFileStreamingLogger(
        fileSystemUntraced: fileSystem,
        logger: Logger.detached(''),
        buildDirUri: tempUri,
        action: (_) async {},
      );

      expect(stdoutFile.readAsStringSync(), isEmpty);
      expect(stderrFile.readAsStringSync(), isEmpty);
    });
  });

  test(
    'withFileStreamingLogger flushes and closes when action throws',
    () async {
      await inTempDir((tempUri) async {
        const fileSystem = LocalFileSystem();
        await expectLater(
          withFileStreamingLogger<void>(
            fileSystemUntraced: fileSystem,
            logger: Logger.detached(''),
            buildDirUri: tempUri,
            action: (wrappedLogger) async {
              wrappedLogger.fine('before throw');
              wrappedLogger.warning('warn before throw');
              throw StateError('boom');
            },
          ),
          throwsStateError,
        );

        expect(
          File.fromUri(tempUri.resolve('stdout.txt')).readAsStringSync(),
          'before throw\n',
        );
        expect(
          File.fromUri(tempUri.resolve('stderr.txt')).readAsStringSync(),
          'warn before throw\n',
        );
      });
    },
  );
}
