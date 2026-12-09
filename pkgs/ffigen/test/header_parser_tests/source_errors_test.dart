// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';

import 'package:ffigen/src/context.dart';
import 'package:ffigen/src/header_parser.dart' as parser;
import 'package:ffigen/src/strings.dart' as strings;
import 'package:logging/logging.dart';
import 'package:test/test.dart';

import '../test_utils.dart';

String configFor(String header) =>
    '''
${strings.name}: 'NativeLibrary'
${strings.description}: 'Source errors test'
${strings.output}: 'unused'
${strings.headers}:
  ${strings.entryPoints}:
    - '${absPath('test/header_parser_tests/$header')}'
''';

void main() {
  group('source_errors', () {
    test('HeaderParserException contains clang diagnostics', () {
      final config = testConfig(configFor('source_errors.h'));
      try {
        parser.parse(testContext(config));
        fail('Expected HeaderParserException');
      } on parser.HeaderParserException catch (e) {
        expect(
          e.message,
          allOf(
            contains('Skipped generating bindings due to errors'),
            // Each clang diagnostic includes the source location.
            predicate<String>(
              (message) => 'source_errors.h'.allMatches(message).length >= 2,
              'contains multiple diagnostics for source_errors.h',
            ),
          ),
        );
      }
    });

    test('diagnostics are included even with quiet logging', () {
      final config = testConfig(configFor('source_errors.h'));
      final tmpDir = Directory.systemTemp.createTempSync(
        'ffigen source errors test ',
      );
      addTearDown(() => tmpDir.deleteSync(recursive: true));
      final context = Context(
        createTestLogger(level: Level.OFF),
        config,
        tmpDir: tmpDir.path,
      );
      try {
        parser.parse(context);
        fail('Expected HeaderParserException');
      } on parser.HeaderParserException catch (e) {
        expect(e.message, contains('source_errors.h'));
      }
    });

    test('valid header parses without exception', () {
      final library = parser.parse(
        testContext(testConfig(configFor('source_errors_valid.h'))),
      );
      expect(library.bindings, isNotEmpty);
    });
  });
}
