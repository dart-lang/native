// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'package:logging/logging.dart';
import 'package:swift2objc/src/ast/ast.dart';
import 'package:swift2objc/src/context.dart';
import 'package:swift2objc/src/generator/generator.dart';
import 'package:swift2objc/src/transformer/transformer.dart';
import 'package:test/test.dart';

import 'ast_test_utils.dart';

void main() {
  final context = Context(Logger.root);

  test(
    'strips backticks from wrapper names but preserves Swift references',
    () {
      final nestedEnum = makeEnum(
        '`Type`',
        cases: [makeEnumCase('e:`Type`:foo', 'foo')],
      );
      final outerClass = makeClass(
        'SKProductDiscount',
        nestedDeclarations: [nestedEnum],
      );
      outerClass.nestedDeclarations.fillNestingParents(outerClass);

      final transformed =
          transform(context, [outerClass], filter: (_) => true).single
              as ClassDeclaration;
      final nestedWrapper =
          transformed.nestedDeclarations.single as ClassDeclaration;

      expect(transformed.name, equals('SKProductDiscountWrapper'));
      expect(nestedWrapper.name, equals('TypeWrapper'));
      expect(
        nestedWrapper.wrappedInstance!.type.swiftType,
        equals(r'SKProductDiscount.`Type`'),
      );

      final generated = generate([transformed]);
      expect(generated, contains('public class TypeWrapper'));
      expect(
        generated,
        contains(r'var wrappedInstance: SKProductDiscount.`Type`'),
      );
      expect(generated, contains(r'TypeWrapper(SKProductDiscount.`Type`.foo)'));
      expect(generated, isNot(contains('operatorOverload')));
    },
  );

  test(
    'strips backticks from global wrapper names and preserves references',
    () {
      final function = makeGlobalFunc('`repeat`');
      final variable = makeGlobalVar('`default`');

      final transformed =
          transform(context, [function, variable], filter: (_) => true).single
              as ClassDeclaration;

      expect(transformed.name, equals('GlobalsWrapper'));
      expect(
        transformed.methods.map((method) => method.name),
        contains('repeatWrapper'),
      );
      expect(
        transformed.properties.map((property) => property.name),
        contains('defaultWrapper'),
      );

      final generated = generate([transformed]);
      expect(generated, contains('public func repeatWrapper()'));
      expect(generated, contains(r'return `repeat`()'));
      expect(generated, contains('static public var defaultWrapper: Int'));
      expect(generated, contains(r'`default`'));
      expect(generated, isNot(contains('operatorOverload')));
    },
  );
}
