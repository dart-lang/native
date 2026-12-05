// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'package:ffigen/src/header_parser.dart' as parser;
import 'package:ffigen/src/strings.dart' as strings;
import 'package:test/test.dart';

import '../test_utils.dart';

void main() {
  test('HeaderParserException includes the clang diagnostics', () {
    final header = absPath('test/header_parser_tests/source_errors.h');
    final context = testContext(
      testConfig('''
${strings.name}: 'NativeLibrary'
${strings.description}: 'Source errors test'
${strings.output}: 'unused'
${strings.headers}:
  ${strings.entryPoints}:
    - '$header'
'''),
    );

    expect(
      () => parser.parse(context),
      throwsA(
        isA<parser.HeaderParserException>().having(
          (e) => e.message,
          'message',
          allOf(
            startsWith(
              'Skipped generating bindings due to errors in source files:',
            ),
            contains('source_errors.h:5:'),
            contains("expected ')'"),
          ),
        ),
      ),
    );
  });
}
