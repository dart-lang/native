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

    test('splits on tabs', () {
      expect(
        splitCommandLine('java\t-jar\tsummarizer.jar'),
        ['java', '-jar', 'summarizer.jar'],
      );
      expect(
        splitCommandLine('java \t -jar  summarizer.jar'),
        ['java', '-jar', 'summarizer.jar'],
      );
    });

    test('tabs inside quotes do not separate arguments', () {
      expect(
        splitCommandLine('tool "arg\twith\ttabs" plain'),
        ['tool', 'arg\twith\ttabs', 'plain'],
      );
    });

    test('empty quoted argument produces an empty string', () {
      expect(
        splitCommandLine('tool "" plain'),
        ['tool', '', 'plain'],
      );
    });

    test('spaced executable path with Windows backslashes', () {
      expect(
        splitCommandLine(
            '"C:\\Program Files\\Java\\bin\\java.exe" -jar summarizer.jar'),
        ['C:\\Program Files\\Java\\bin\\java.exe', '-jar', 'summarizer.jar'],
      );
    });

    test('quotes may appear in the middle of an argument', () {
      expect(
        splitCommandLine('tool pre"quoted value"post'),
        ['tool', 'prequoted valuepost'],
      );
    });

    test('unterminated quote treats the remainder as one argument', () {
      expect(
        splitCommandLine('tool "unterminated arg with spaces'),
        ['tool', 'unterminated arg with spaces'],
      );
    });

    test('empty command produces no arguments', () {
      expect(splitCommandLine(''), isEmpty);
      expect(splitCommandLine('   '), isEmpty);
      expect(splitCommandLine('\t \t'), isEmpty);
    });
  });
}
