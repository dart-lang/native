// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';

import 'package:ffigen/src/config_provider/config_types.dart';
import 'package:ffigen/src/config_provider/utils.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  group('matchesFull', () {
    test('matches only when entire string matches', () {
      final re = RegExp('[a-z]+');
      expect(matchesFull(re, 'abc'), isTrue);
      expect(matchesFull(re, 'abc123'), isFalse);
      expect(matchesFull(re, '123abc'), isFalse);
      expect(matchesFull(re, ''), isFalse);
    });

    test('matches empty string when pattern allows empty', () {
      expect(matchesFull(RegExp('[a-z]*'), ''), isTrue);
      expect(matchesFull(RegExp('.*'), ''), isTrue);
    });

    test('works with String patterns', () {
      expect(matchesFull('hello', 'hello'), isTrue);
      expect(matchesFull('hello', 'hello world'), isFalse);
      expect(matchesFull('hello', 'say hello'), isFalse);
    });
  });

  group('globToRegExp', () {
    test('double star matches across path separators and leading paths', () {
      final re = globToRegExp('**functions.h');
      expect(re.hasMatch('functions.h'), isTrue);
      expect(re.hasMatch('/usr/include/functions.h'), isTrue);
      expect(re.hasMatch('../test/header_parser_tests/functions.h'), isTrue);
      expect(re.hasMatch('/a/b/my_functions.h'), isTrue);
      expect(re.hasMatch('/a/b/functions.h.bak'), isFalse);
    });

    test('single star does not match forward slashes', () {
      final re = globToRegExp('include/*.h');
      expect(re.hasMatch('include/foo.h'), isTrue);
      expect(re.hasMatch('include/.h'), isTrue);
      expect(re.hasMatch('include/sub/foo.h'), isFalse);
      expect(re.hasMatch('other/include/foo.h'), isFalse);
    });

    test('question mark matches single non-slash character', () {
      final re = globToRegExp('foo?.h');
      expect(re.hasMatch('fooa.h'), isTrue);
      expect(re.hasMatch('foo1.h'), isTrue);
      expect(re.hasMatch('foo.h'), isFalse);
      expect(re.hasMatch('fooab.h'), isFalse);
      expect(re.hasMatch('foo/.h'), isFalse);
    });

    test('escapes regex special characters and Windows backslashes', () {
      final re = globToRegExp(r'C:\foo\bar+(1)[test]\*.h');
      expect(re.hasMatch(r'C:\foo\bar+(1)[test]\header.h'), isTrue);
      expect(re.hasMatch(r'C:\foo\barr1t\header.h'), isFalse);

      final dotRe = globToRegExp('a.h');
      expect(dotRe.hasMatch('a.h'), isTrue);
      expect(dotRe.hasMatch('axh'), isFalse);

      final specialRe = globToRegExp(r'^a$b|c{1}(d)+[e]\f');
      expect(specialRe.hasMatch(r'^a$b|c{1}(d)+[e]\f'), isTrue);
    });

    test('handles empty pattern and triple star', () {
      expect(globToRegExp('').hasMatch(''), isTrue);
      expect(globToRegExp('').hasMatch('a'), isFalse);
      expect(globToRegExp('***').hasMatch('a/b/c'), isTrue);
    });
  });

  group('GlobHeaderFilter', () {
    final abs = Platform.isWindows ? r'C:\' : '/';

    test('includes all headers when includeGlobs is empty', () {
      final filter = GlobHeaderFilter();
      expect(
        filter.shouldInclude(
          Uri.file(p.joinAll([abs, 'any', 'path', 'foo.h'])),
        ),
        isTrue,
      );
    });

    test('includes only matching headers when includeGlobs is non-empty', () {
      final filter = GlobHeaderFilter(
        includeGlobs: [
          globToRegExp('**foo.h'),
          globToRegExp(normalizePath('**/bar/*.h', null)),
        ],
      );
      expect(
        filter.shouldInclude(Uri.file(p.joinAll([abs, 'a', 'b', 'foo.h']))),
        isTrue,
      );
      expect(
        filter.shouldInclude(Uri.file(p.joinAll([abs, 'a', 'bar', 'baz.h']))),
        isTrue,
      );
      if (!Platform.isWindows) {
        expect(
          filter.shouldInclude(
            Uri.file(p.joinAll([abs, 'a', 'bar', 'sub', 'baz.h'])),
          ),
          isFalse,
        );
      }
      expect(
        filter.shouldInclude(Uri.file(p.joinAll([abs, 'a', 'b', 'other.h']))),
        isFalse,
      );
    });
  });
}
