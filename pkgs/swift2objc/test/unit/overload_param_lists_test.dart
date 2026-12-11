// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'package:swift2objc/src/ast/ast.dart';
import 'package:swift2objc/src/transformer/transform_function.dart';
import 'package:test/test.dart';

Parameter _param(String name, {bool hasDefault = false}) =>
    Parameter(name: name, type: intType, hasDefaultValue: hasDefault);

List<List<String>> _overloads(
  List<Parameter> params, [
  List<MemberSignature> otherSiblings = const [],
]) {
  final siblings = [(name: 'f', params: params), ...otherSiblings];
  return [
    for (final list in overloadParamLists('f', params, siblings))
      [for (final p in list) p.name],
  ];
}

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

    test('skips an overload that clashes with a sibling without params', () {
      // func f() and func f(a: Int = 1): calling f() is valid Swift and
      // resolves to the first one, so f(a:) mustn't get an f() wrapper.
      expect(
        _overloads([_param('a', hasDefault: true)], [(name: 'f', params: [])]),
        [
          ['a'],
        ],
      );
    });

    test('skips an overload that clashes with a defaulted sibling', () {
      // func f(a: Int = 1) and func f(b: Int = 2): both could be called as f().
      expect(
        _overloads(
          [_param('a', hasDefault: true)],
          [
            (name: 'f', params: [_param('b', hasDefault: true)]),
          ],
        ),
        [
          ['a'],
        ],
      );
    });

    test('keeps overloads that only clash with differently named members', () {
      expect(
        _overloads([_param('a', hasDefault: true)], [(name: 'g', params: [])]),
        [
          ['a'],
          <String>[],
        ],
      );
    });

    test('keeps overloads with different labels from a sibling', () {
      expect(
        _overloads(
          [_param('a'), _param('b', hasDefault: true)],
          [
            (name: 'f', params: [_param('b')]),
          ],
        ),
        [
          ['a', 'b'],
          ['a'],
        ],
      );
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
