// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'package:jnigen/src/elements/elements.dart';
import 'package:test/test.dart';

void main() {
  group('PrimitiveType.fromJson', () {
    test('parses known primitives', () {
      expect(PrimitiveType.fromJson({'name': 'int'}).name, 'int');
      expect(PrimitiveType.fromJson({'name': 'boolean'}).name, 'boolean');
      expect(PrimitiveType.fromJson({'name': 'void'}).name, 'void');
    });

    test('throws a FormatException naming the bad primitive', () {
      // Regression test for https://github.com/dart-lang/native/issues/3871:
      // the doclet used to serialize a TYPE_USE-annotated primitive as
      // "@org.jetbrains.annotations.Nullable int", which crashed here with a
      // bare null-check error instead of naming the bad type.
      expect(
        () => PrimitiveType.fromJson({
          'name': '@org.jetbrains.annotations.Nullable int',
        }),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('@org.jetbrains.annotations.Nullable int'),
          ),
        ),
      );
    });
  });
}
