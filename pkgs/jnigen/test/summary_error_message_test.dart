// Copyright (c) 2024, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'package:jnigen/src/config/config.dart';
import 'package:jnigen/src/summary/summary.dart';
import 'package:test/test.dart';

void main() {
  group('getSummary', () {
    test('empty summarizer command throws a descriptive error', () async {
      final config = JniGenerator(
        input: Input(
          classes: const ['java.lang.Object'],
          summarizerCommand: '  \t ',
        ),
        output: Output(
          dart: DartOutput(
            path: Uri.file('unused.dart'),
            structure: OutputStructure.singleFile,
          ),
        ),
      );

      try {
        await getSummary(config);
        fail('Expected SummaryParseException');
      } on SummaryParseException catch (e) {
        expect(e.message, contains('summarizer command cannot be empty'));
      }
    });
  });

  group('getActionableSummaryParseMessage', () {
    test('returns actionable message for unsupported classfile version', () {
      const stderr = '''
Exception in thread "main" java.lang.RuntimeException
Caused by: java.lang.IllegalArgumentException: Unsupported class file major version 66
''';

      final message = getActionableSummaryParseMessage(stderr);

      expect(message, isNotNull);
      expect(message, contains('class file version 66'));
      expect(message, contains('JDK version (17 to 21)'));
      expect(message, contains('javac --release 17'));
    });

    test('returns null for unrelated stderr', () {
      const stderr = 'Not found: [com.github.dart_lang.jnigen.DoesNotExist]';

      final message = getActionableSummaryParseMessage(stderr);

      expect(message, isNull);
    });
  });
}
