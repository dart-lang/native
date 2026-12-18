// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'package:swift2objc/src/ast/ast.dart';
import 'package:swift2objc/src/transformer/transform_function.dart';
import 'package:test/test.dart';

Parameter _param(String name, {bool hasDefault = false}) =>
    Parameter(name: name, type: intType, hasDefaultValue: hasDefault);

List<List<String>> _overloads(List<Parameter> params) => [
  for (final list in overloadParamLists(params)) [for (final p in list) p.name],
];

void main() {
  group('overloadParamLists', () {
    test('no default values', () {
      expect(_overloads([_param('a'), _param('b')]), [
        ['a', 'b'],
      ]);
    });

    test('omits defaulted params starting from the last', () {
      expect(
        _overloads([
          _param('a'),
          _param('b', hasDefault: true),
          _param('c', hasDefault: true),
        ]),
        [
          ['a', 'b', 'c'],
          ['a', 'b'],
          ['a'],
        ],
      );
    });

    test('skips required params between defaulted ones', () {
      expect(
        _overloads([
          _param('a', hasDefault: true),
          _param('b'),
          _param('c', hasDefault: true),
        ]),
        [
          ['a', 'b', 'c'],
          ['a', 'b'],
          ['b'],
        ],
      );
    });

    test('unnamed defaulted param followed by required unnamed param', () {
      // f(_ a: Int = 1, _ b: Int) can't be called as f(5).
      expect(_overloads([_param('_', hasDefault: true), _param('_')]), [
        ['_', '_'],
      ]);
    });

    test('unnamed defaulted param followed by named param', () {
      expect(_overloads([_param('_', hasDefault: true), _param('b')]), [
        ['_', 'b'],
        ['b'],
      ]);
    });
  });

  group('overloadId', () {
    test('keeps the original id for the full overload', () {
      expect(overloadId('c:f', 0), 'c:f');
    });

    test('adds a suffix for the other overloads', () {
      expect(overloadId('c:f', 1), isNot('c:f'));
      expect(overloadId('c:f', 1), isNot(overloadId('c:f', 2)));
    });
  });
}
