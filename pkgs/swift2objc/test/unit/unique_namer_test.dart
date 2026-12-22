// Copyright (c) 2024, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'package:swift2objc/src/transformer/unique_namer.dart';
import 'package:test/test.dart';

void main() {
  group('UniqueNamer Sanitization Tests', () {
    late UniqueNamer namer;

    setUp(() {
      namer = UniqueNamer();
    });

    test('converts basic operators to valid names', () {
      expect(namer.makeUnique('+'), equals('add'));
      expect(namer.makeUnique('-'), equals('subtract'));
      expect(namer.makeUnique('=='), equals('equals'));
    });

    test('handles custom multi-character operators', () {
      expect(namer.makeUnique('***'), equals('operatorOverload'));
    });

    test('falls back to ASCII for unknown symbols', () {
      final result = namer.makeUnique(r'$');
      expect(result, equals('operatorOverload'));
    });

    test('preserves uniqueness even after sanitization', () {
      namer.makeUnique('add');
      expect(namer.makeUnique('+'), equals('add1'));
    });

    test('handles mixed alphanumeric and symbols', () {
      expect(namer.makeUnique('set+value'), equals('operatorOverload'));
    });

    test('returns unnamed for empty strings', () {
      expect(namer.makeUnique(''), equals('unnamed'));
    });

    test('handles multiple mixed alphanumeric and symbols', () {
      expect(namer.makeUnique('set+value'), equals('operatorOverload'));
      expect(namer.makeUnique('get-item'), equals('operatorOverload1'));
    });

    test('normalizes backtick-escaped used names for collisions', () {
      final used = UniqueNamer([r'`foo`']);
      expect(used.makeUnique('foo'), equals('foo1'));
    });

    test('preserves backtick-escaped identifiers when making unique', () {
      expect(namer.makeUnique(r'`in`'), equals(r'`in`'));
      expect(namer.makeUnique(r'`in`'), equals(r'`in1`'));
    });

    test('reserve normalizes escaped identifiers', () {
      namer.reserve(r'`instance`');
      expect(namer.makeUnique('instance'), equals('instance1'));
    });
  });
}
