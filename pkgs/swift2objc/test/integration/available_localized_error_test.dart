// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

@TestOn('mac-os')
library;

import 'dart:io';

import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:swift2objc/swift2objc.dart';
import 'package:test/test.dart';

import '../utils.dart';

void main() {
  group('LocalizedError extension availability', () {
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync(
        'swift2objc_available_localized_error_',
      );
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test(
      'omits older member @available annotations on synthesized extensions',
      () async {
        const swiftSource = '''
import Foundation

@available(iOS 100, macOS 123.0.0, *)
public class NewError: LocalizedError {
  public var errorDescription: String? { return "err" }
}

@available(iOS 100, macOS 123.0.0, *)
extension NewError {
  @available(iOS 101, macOS 124, *)
  public func newerExtMethod() -> Int { return 2 }
}
''';

        final inputFile = p.join(tempDir.path, 'input.swift');
        File(inputFile).writeAsStringSync(swiftSource);
        final outputFile = p.join(tempDir.path, 'output.swift');
        final workDir = Directory(p.join(tempDir.path, 'work'))..createSync();

        final severeLogs = <LogRecord>[];
        final logger = Logger.detached('available_localized_error_test')
          ..level = Level.ALL;
        logger.onRecord.listen((record) {
          if (record.level >= Level.SEVERE) {
            severeLogs.add(record);
          }
        });

        await Swift2ObjCGenerator(
          inputs: [
            FilesInputConfig(
              files: [Uri.file(inputFile)],
              tempModuleName: 'temp_available_localized_error',
            ),
          ],
          outputFile: Uri.file(outputFile),
          tempDir: workDir.uri,
        ).generate(logger: logger);

        expect(severeLogs, isEmpty);

        // Compile the generated Swift wrapper with swiftc. Previously this
        // failed with "error: 'helpAnchor' cannot be introduced before
        // enclosing extension" because Foundation's synthesized extension
        // members emitted older macOS/iOS @available versions inside an
        // @available(macOS, introduced: 123.0.0) extension.
        await expectValidSwift([inputFile, outputFile]);

        final output = File(outputFile).readAsStringSync();
        final extMatch = RegExp(
          r'((?:@available\([^\n]+\)\n)+)@objc extension NewErrorWrapper \{([\s\S]*?)\n\}',
        ).firstMatch(output);
        expect(
          extMatch,
          isNotNull,
          reason: 'Expected an @available extension for NewErrorWrapper',
        );

        final extHeader = extMatch!.group(1)!;
        final extBody = extMatch.group(2)!;
        expect(extHeader, contains('@available(iOS, introduced: 100)'));
        expect(extHeader, contains('@available(macOS, introduced: 123.0.0)'));

        // Strictly newer member annotations are preserved.
        expect(extBody, contains('@available(iOS, introduced: 101)'));
        expect(extBody, contains('@available(macOS, introduced: 124)'));

        // No member inside the extension emits an older iOS or macOS
        // introduced version.
        for (final match in RegExp(
          r'@available\((iOS|macOS), introduced: (\d+)',
        ).allMatches(extBody)) {
          final platform = match.group(1)!;
          final major = int.parse(match.group(2)!);
          final minMajor = platform == 'iOS' ? 100 : 123;
          expect(
            major,
            greaterThan(minMajor),
            reason:
                'Found redundant/older member annotation ${match.group(0)} '
                'inside NewErrorWrapper extension',
          );
        }
      },
      timeout: const Timeout(Duration(minutes: 2)),
    );
  });
}
