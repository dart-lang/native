// Copyright (c) 2024, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'package:logging/logging.dart';
import 'package:swift2objc/src/ast/ast.dart';
import 'package:swift2objc/src/config.dart';
import 'package:swift2objc/src/context.dart';
import 'package:swift2objc/src/transformer/transformer.dart';
import 'package:swift2objc/swift2objc.dart' as public_ast;
import 'package:test/test.dart';

void main() {
  final context = Context(Logger.root);
  final includeStructs = [
    public_ast.Visitor(struct: (s) => s.isIncluded = true),
  ];

  group('Implicit Initializer Generation', () {
    test('generates implicit init for struct with stored properties', () {
      final struct = StructDeclaration(
        id: 'TestStruct',
        name: 'Person',
        source: null,
        availability: [],
        properties: [
          PropertyDeclaration(
            id: 'TestStruct::name',
            name: 'name',
            lineNumber: 1,
            source: null,
            availability: [],
            type: stringType,
            hasSetter: true,
            isStatic: false,
          ),
          PropertyDeclaration(
            id: 'TestStruct::age',
            name: 'age',
            lineNumber: 2,
            source: null,
            availability: [],
            type: intType,
            hasSetter: true,
            isStatic: false,
          ),
        ],
        initializers: [],
      );

      final result =
          transform(context, [struct], visitors: includeStructs).single
              as ClassDeclaration;

      expect(result.initializers.length, equals(1));
      expect(result.initializers.first.params.length, equals(2));
      expect(result.initializers.first.params[0].name, equals('name'));
      expect(result.initializers.first.params[1].name, equals('age'));
    });

    test('does not generate implicit init when explicit init exists', () {
      final struct = StructDeclaration(
        id: 'TestStruct',
        name: 'Person',
        source: null,
        availability: [],
        properties: [
          PropertyDeclaration(
            id: 'TestStruct::name',
            name: 'name',
            source: null,
            availability: [],
            type: stringType,
            hasSetter: true,
            isStatic: false,
          ),
        ],
        initializers: [
          // Has explicit initializer
          InitializerDeclaration(
            id: 'TestStruct::init',
            source: null,
            availability: [],
            params: [],
            hasObjCAnnotation: true,
            isOverriding: false,
            throws: false,
            async: false,
            isFailable: false,
          ),
        ],
      );

      final result =
          transform(context, [struct], visitors: includeStructs).single
              as ClassDeclaration;

      expect(result.initializers.length, equals(1));
      expect(result.initializers.first.params, isEmpty);
    });

    test('excludes static properties from implicit init', () {
      final struct = StructDeclaration(
        id: 'TestStruct',
        name: 'Config',
        source: null,
        availability: [],
        properties: [
          PropertyDeclaration(
            id: 'TestStruct::name',
            name: 'name',
            source: null,
            availability: [],
            type: stringType,
            hasSetter: true,
            isStatic: false,
          ),
          PropertyDeclaration(
            id: 'TestStruct::defaultName',
            name: 'defaultName',
            source: null,
            availability: [],
            type: stringType,
            hasSetter: true,
            isStatic: true,
          ),
        ],
        initializers: [],
      );

      final result =
          transform(context, [struct], visitors: includeStructs).single
              as ClassDeclaration;

      expect(result.initializers.length, equals(1));
      expect(result.initializers.first.params.length, equals(1));
      expect(result.initializers.first.params[0].name, equals('name'));
    });

    test('excludes computed properties (no setter) from implicit init', () {
      final struct = StructDeclaration(
        id: 'TestStruct',
        name: 'Person',
        source: null,
        availability: [],
        properties: [
          PropertyDeclaration(
            id: 'TestStruct::firstName',
            name: 'firstName',
            source: null,
            availability: [],
            type: stringType,
            hasSetter: true,
            isStatic: false,
          ),
          PropertyDeclaration(
            id: 'TestStruct::fullName',
            name: 'fullName',
            source: null,
            availability: [],
            type: stringType,
            hasSetter: false,
            isStatic: false,
            hasExplicitGetter: true,
          ),
        ],
        initializers: [],
      );

      final result =
          transform(context, [struct], visitors: includeStructs).single
              as ClassDeclaration;

      expect(result.initializers.length, equals(1));
      expect(result.initializers.first.params.length, equals(1));
      expect(result.initializers.first.params[0].name, equals('firstName'));
    });

    test('handles default const initializers list without throwing', () {
      final struct = StructDeclaration(
        id: 'TestStruct',
        name: 'Point',
        source: null,
        availability: const [],
        properties: [
          PropertyDeclaration(
            id: 'TestStruct::x',
            name: 'x',
            source: null,
            availability: const [],
            type: intType,
            hasSetter: true,
            isStatic: false,
          ),
        ],
      );

      final result =
          transform(context, [struct], visitors: includeStructs).single
              as ClassDeclaration;

      expect(result.initializers.length, equals(1));
      expect(result.initializers.first.id, equals('TestStruct-implicit_init'));
      expect(result.initializers.first.params.map((p) => p.name), ['x']);
    });

    test('skips built-in structs', () {
      final struct = StructDeclaration(
        id: 'BuiltInStruct',
        name: 'BuiltIn',
        source: builtInInputConfig,
        availability: const [],
        properties: [
          PropertyDeclaration(
            id: 'BuiltInStruct::value',
            name: 'value',
            source: builtInInputConfig,
            availability: const [],
            type: intType,
            hasSetter: true,
            isStatic: false,
          ),
        ],
      );

      final result = transform(context, [struct], visitors: includeStructs);

      expect(result, isEmpty);
      expect(struct.initializers, isEmpty);
    });

    test('synthesizes implicit init for nested struct inside struct with '
        'explicit init', () {
      final nestedStruct = StructDeclaration(
        id: 'Outer::Inner',
        name: 'Inner',
        source: null,
        availability: const [],
        properties: [
          PropertyDeclaration(
            id: 'Outer::Inner::value',
            name: 'value',
            source: null,
            availability: const [],
            type: intType,
            hasSetter: true,
            isStatic: false,
          ),
        ],
      );
      final outerStruct = StructDeclaration(
        id: 'Outer',
        name: 'Outer',
        source: null,
        availability: const [],
        initializers: [
          InitializerDeclaration(
            id: 'Outer::init',
            source: null,
            availability: const [],
            params: [],
            hasObjCAnnotation: true,
            isOverriding: false,
            throws: false,
            async: false,
            isFailable: false,
          ),
        ],
        nestedDeclarations: [nestedStruct],
      );
      nestedStruct.nestingParent = outerStruct;

      final outerResult =
          transform(context, [outerStruct], visitors: includeStructs).single
              as ClassDeclaration;

      expect(outerResult.initializers.length, equals(1));
      expect(outerResult.initializers.first.id, equals('Outer::init'));
      final innerResult =
          outerResult.nestedDeclarations.single as ClassDeclaration;
      expect(innerResult.initializers.length, equals(1));
      expect(
        innerResult.initializers.first.id,
        equals('Outer::Inner-implicit_init'),
      );
      expect(innerResult.initializers.first.params.map((p) => p.name), [
        'value',
      ]);
    });

    test(
      'does not generate implicit init for struct with no stored properties',
      () {
        final struct = StructDeclaration(
          id: 'EmptyStruct',
          name: 'Empty',
          source: null,
          availability: const [],
          properties: [
            PropertyDeclaration(
              id: 'EmptyStruct::computed',
              name: 'computed',
              source: null,
              availability: const [],
              type: intType,
              hasSetter: false,
              isStatic: false,
              hasExplicitGetter: true,
            ),
            PropertyDeclaration(
              id: 'EmptyStruct::staticProp',
              name: 'staticProp',
              source: null,
              availability: const [],
              type: intType,
              hasSetter: true,
              isStatic: true,
            ),
          ],
        );

        final result =
            transform(context, [struct], visitors: includeStructs).single
                as ClassDeclaration;

        expect(result.initializers, isEmpty);
      },
    );
  });
}
