// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'package:ffigen/src/config_provider/config.dart';
import 'package:ffigen/src/header_parser/parser.dart' as parser;
import 'package:test/test.dart';

import '../test_utils.dart';

void main() {
  test('HeaderParserException message includes clang diagnostics', () {
    final header = absPath('test/header_parser_tests/source_errors.h');
    final context = testContext(
      FfiGenerator(
        output: Output(dart: DartOutput(path: Uri.file('unused'))),
        input: Input(entryPoints: [Uri.file(header)]),
      ),
    );

    expect(
      () => parser.parse(context),
      throwsA(
        isA<parser.HeaderParserException>().having(
          (e) => e.message,
          'message',
          allOf(
            contains('Skipped generating bindings due to errors'),
            contains('Header $header: Total errors/warnings: 2.'),
            contains('source_errors.h:5:2: warning: "source_errors_warning"'),
            contains(
              "source_errors.h:7:1: error: unknown type name 'missing_type'",
            ),
          ),
        ),
      ),
    );
  });
}
