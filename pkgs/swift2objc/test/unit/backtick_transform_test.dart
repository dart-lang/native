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

  test('uses a private typealias for static references to `Type` enum', () {
    final nestedEnum = makeEnum(
      r'`Type`',
      isIncluded: true,
      properties: [
        makeProp('p:staticProperty', 'staticProperty', intType, isStatic: true),
      ],
      methods: [
        MethodDeclaration(
          id: 'm:staticMethod',
          name: 'staticMethod',
          source: null,
          availability: const [],
          returnType: intType,
          params: [Parameter(name: '_', internalName: r'`in`', type: intType)],
          isStatic: true,
        ),
      ],
      initializers: [
        makeInit(
          'i:init',
          params: [Parameter(name: 'value', type: intType)],
        ),
      ],
      cases: [
        makeEnumCase('e:plain', 'plain'),
        makeEnumCase(
          'e:value',
          'value',
          params: [EnumCaseParam(name: '', type: intType)],
        ),
      ],
    );
    final outerClass = makeClass(
      'SKProductDiscount',
      isIncluded: true,
      nestedDeclarations: [nestedEnum],
    );
    outerClass.nestedDeclarations.fillNestingParents(outerClass);

    final transformed =
        transform(context, [outerClass]).single as ClassDeclaration;
    final nestedWrapper =
        transformed.nestedDeclarations.single as ClassDeclaration;
    final generated = generate([transformed]);

    expect(nestedWrapper.name, equals('TypeWrapper'));
    expect(
      nestedWrapper.wrappedInstance!.type.swiftType,
      equals(r'SKProductDiscount.`Type`'),
    );
    expect(
      generated,
      contains(r'private typealias _Wrapped = SKProductDiscount.`Type`'),
    );
    expect(
      generated,
      contains(r'var wrappedInstance: SKProductDiscount.`Type`'),
    );
    expect(generated, contains('_Wrapped.staticProperty'));
    expect(generated, contains(r'_Wrapped.staticMethod(`in`)'));
    expect(generated, contains('_Wrapped.plain'));
    expect(generated, contains('_Wrapped.value(arg0)'));
    expect(generated, contains('_Wrapped(value: value)'));
    expect(generated, isNot(contains(r'SKProductDiscount.`Type`.')));
    expect(generated, isNot(contains('operatorOverload')));
  });

  test('aliases escaped caseless enums without a wrapped instance', () {
    final namespace = makeEnum(
      r'`switch`',
      isIncluded: true,
      properties: [makeProp('p:value', 'value', intType, isStatic: true)],
      methods: [makeMethod('m:read', 'read', intType, isStatic: true)],
    );
    final generated = generate(transform(context, [namespace]));

    expect(generated, contains(r'private typealias _Wrapped = `switch`'));
    expect(generated, contains('_Wrapped.value'));
    expect(generated, contains('_Wrapped.read()'));
    expect(generated, isNot(contains('wrappedInstance')));
  });

  test('uniquifies wrapper typealias against escaped member names', () {
    final cls = makeClass(
      r'`repeat`',
      isIncluded: true,
      properties: [makeProp('p:_Wrapped', r'`_Wrapped`', intType)],
      methods: [
        MethodDeclaration(
          id: 'm:make',
          name: 'make',
          source: null,
          availability: const [],
          returnType: intType,
          params: const [],
          isStatic: true,
        ),
      ],
    );

    final generated = generate(transform(context, [cls]));

    expect(generated, contains(r'private typealias _Wrapped1 = `repeat`'));
    expect(generated, contains('_Wrapped1.make()'));
    expect(generated, contains(r'var wrappedInstance: `repeat`'));
  });

  test('strips backticks from tuple class names but keeps tuple labels', () {
    final cls = makeClass(
      'TupleHolder',
      isIncluded: true,
      methods: [
        makeMethod(
          'm:makeTuple',
          'makeTuple',
          TupleType([
            TupleElement(label: r'`repeat`', type: intType),
            TupleElement(label: r'`where`', type: stringType),
          ]),
        ),
      ],
    );

    final generated = generate(transform(context, [cls]));

    expect(
      generated,
      contains('class Tuple_repeat_Int_where_String: NSObject'),
    );
    expect(
      generated,
      contains(r'var wrappedInstance: (`repeat`: Int, `where`: String)'),
    );
    expect(generated, contains(r'@objc public var `repeat`: Int'));
    expect(generated, contains(r'wrappedInstance.`repeat`'));
    expect(generated, isNot(contains('operatorOverload')));
  });

  test('preserves escaped parameter references and unique local names', () {
    final otherClass = makeClass('OtherClass', isIncluded: true);
    final function = GlobalFunctionDeclaration(
      id: 'gf:make',
      isIncluded: true,
      name: 'make',
      source: null,
      availability: const [],
      params: [Parameter(name: '_', internalName: 'result', type: intType)],
      returnType: otherClass.asDeclaredType,
    );
    final escapedParamFunction = GlobalFunctionDeclaration(
      id: 'gf:escaped',
      isIncluded: true,
      name: 'escaped',
      source: null,
      availability: const [],
      params: [Parameter(name: '_', internalName: r'`in`', type: intType)],
      returnType: intType,
    );

    final generated = generate(
      transform(context, [otherClass, function, escapedParamFunction]),
    );

    expect(generated, contains(r'func escapedWrapper(_ `in`: Int) -> Int'));
    expect(generated, contains(r'return escaped(`in`)'));
    expect(generated, contains('func makeWrapper(_ result: Int)'));
    expect(generated, contains('let result1 = make(result)'));
    expect(generated, contains('return OtherClassWrapper(result1)'));
    expect(generated, isNot(contains('operatorOverload')));
  });
}
