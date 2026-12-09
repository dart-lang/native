// Copyright (c) 2025, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'package:jnigen/src/util/string_util.dart';
import 'package:test/test.dart';

void main() {
  group('splitCommandLine', () {
    test('splits on whitespace', () {
      expect(
        splitCommandLine('java -jar ApiSummarizer.jar --backend asm'),
        ['java', '-jar', 'ApiSummarizer.jar', '--backend', 'asm'],
      );
    });

    test('keeps double-quoted sections together', () {
      expect(
        splitCommandLine('dart "C:\\Users\\First Last\\fake summarizer.dart"'),
        ['dart', 'C:\\Users\\First Last\\fake summarizer.dart'],
      );
    });

    test('handles quoted and unquoted arguments mixed', () {
      expect(
        splitCommandLine('tool "arg with space" plain -f'),
        ['tool', 'arg with space', 'plain', '-f'],
      );
    });

    test('collapses consecutive whitespace', () {
      expect(
        splitCommandLine('java  -jar   summarizer.jar'),
        ['java', '-jar', 'summarizer.jar'],
      );
    });

    test('empty command produces no arguments', () {
      expect(splitCommandLine(''), isEmpty);
      expect(splitCommandLine('   '), isEmpty);
    });
  });
}
