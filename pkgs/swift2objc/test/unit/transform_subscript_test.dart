// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'package:swift2objc/src/ast/ast.dart';
import 'package:swift2objc/src/generator/generate_class.dart';
import 'package:swift2objc/src/transformer/transform_compound.dart';
import 'package:swift2objc/src/transformer/transformer.dart';
import 'package:swift2objc/src/transformer/unique_namer.dart';
import 'package:test/test.dart';

void main() {
  SubscriptDeclaration subscript(
    String id,
    List<Parameter> params, {
    bool isStatic = false,
    bool throws = false,
    bool async = false,
    bool hasSetter = true,
    int? line,
  }) => SubscriptDeclaration(
    id: id,
    source: null,
    lineNumber: line,
    availability: [],
    returnType: stringType,
    params: params,
    isStatic: isStatic,
    throws: throws,
    async: async,
    hasSetter: hasSetter,
  );

  Parameter param(String internalName, ReferredType type, {String? label}) =>
      Parameter(name: label ?? '_', internalName: internalName, type: type);

  String transform(List<SubscriptDeclaration> subscripts) {
    final cls = ClassDeclaration(
      id: 'Foo',
      name: 'Foo',
      source: null,
      availability: [],
      subscripts: subscripts,
    );
    final state = TransformationState();
    final wrapper = transformCompound(cls, UniqueNamer(), state);
    return generateClass(wrapper).join('\n');
  }

  group('Subscript transformation', () {
    test('Single Int param becomes getValue and setValue', () {
      final output = transform([
        subscript('Foo::s1', [param('index', intType)]),
      ]);
      expect(
        output,
        contains('''
  @objc public func getValue(_ index: Int) -> String {
    return wrappedInstance[index]
  }
'''),
      );
      expect(
        output,
        contains('''
  @objc public func setValue(_ index: Int, newValue: String) {
    wrappedInstance[index] = newValue
  }
'''),
      );
      expect(output, isNot(contains('subscript(')));
    });

    test('Getter only subscript has no setValue', () {
      final output = transform([
        subscript('Foo::s1', [param('index', intType)], hasSetter: false),
      ]);
      expect(output, contains('@objc public func getValue(_ index: Int)'));
      expect(output, isNot(contains('setValue')));
    });

    test('Subscripts with the same signature get unique names', () {
      final output = transform([
        subscript('Foo::s1', [param('index', intType)], line: 1),
        subscript('Foo::s2', [param('index', intType)], line: 2),
        subscript('Foo::s3', [param('index', intType)], line: 3),
      ]);
      for (final suffix in ['', '1', '2']) {
        expect(output, contains('func getValue$suffix(_ index: Int)'));
        expect(output, contains('func setValue$suffix(_ index: Int, '));
      }
    });

    test('Existing getValue member is not clashed with', () {
      final cls = ClassDeclaration(
        id: 'Foo',
        name: 'Foo',
        source: null,
        availability: [],
        methods: [
          MethodDeclaration(
            id: 'Foo::getValue',
            name: 'getValue',
            source: null,
            availability: [],
            returnType: stringType,
            params: [],
            hasObjCAnnotation: true,
          ),
        ],
        subscripts: [
          subscript('Foo::s1', [param('index', intType)]),
        ],
      );
      final wrapper = transformCompound(
        cls,
        UniqueNamer(),
        TransformationState(),
      );
      final output = generateClass(wrapper).join('\n');
      expect(output, contains('func getValue1(_ index: Int) -> String'));
      expect(
        output,
        contains('func setValue1(_ index: Int, newValue: String)'),
      );
    });

    test('Index parameter named newValue does not clash', () {
      final output = transform([
        subscript('Foo::s1', [param('newValue', intType)]),
      ]);
      expect(
        output,
        contains('''
  @objc public func setValue(_ newValue: Int, newValue newValue1: String) {
    wrappedInstance[newValue] = newValue1
  }
'''),
      );
    });

    test('Labeled subscript keeps its label', () {
      final output = transform([
        subscript('Foo::s1', [param('index', intType, label: 'at')]),
      ]);
      expect(output, contains('func getValue(at index: Int) -> String {'));
      expect(output, contains('return wrappedInstance[at: index]'));
    });

    test('Multiple params become getValue and setValue', () {
      final output = transform([
        subscript('Foo::s1', [param('x', intType), param('y', intType)]),
      ]);
      expect(
        output,
        contains('''
  @objc public func getValue(_ x: Int, _ y: Int) -> String {
    return wrappedInstance[x, y]
  }
'''),
      );
      expect(
        output,
        contains('''
  @objc public func setValue(_ x: Int, _ y: Int, newValue: String) {
    wrappedInstance[x, y] = newValue
  }
'''),
      );
      expect(output, isNot(contains('subscript(')));
    });

    test('No params become getValue and setValue', () {
      final output = transform([subscript('Foo::s1', [])]);
      expect(output, contains('@objc public func getValue() -> String {'));
      expect(output, contains('    return wrappedInstance[]\n'));
      expect(
        output,
        contains('@objc public func setValue(newValue: String) {'),
      );
      expect(output, contains('    wrappedInstance[] = newValue\n'));
    });

    test('Static subscript calls the wrapped type', () {
      final output = transform([
        subscript('Foo::s1', [param('index', intType)], isStatic: true),
      ]);
      expect(
        output,
        contains('''
  @objc static public func getValue(_ index: Int) -> String {
    return Foo[index]
  }
'''),
      );
      expect(
        output,
        contains('''
  @objc static public func setValue(_ index: Int, newValue: String) {
    Foo[index] = newValue
  }
'''),
      );
    });

    test('Optional param becomes getValue and setValue', () {
      final output = transform([
        subscript('Foo::s1', [param('index', OptionalType(intType))]),
      ]);
      expect(
        output,
        contains(
          '@objc public func getValue(_ index: IntWrapper?) -> String {',
        ),
      );
      expect(
        output,
        contains(
          '@objc public func setValue(_ index: IntWrapper?, '
          'newValue: String) {',
        ),
      );
      expect(
        output,
        contains('return wrappedInstance[index?.wrappedInstance]'),
      );
      expect(
        output,
        contains('wrappedInstance[index?.wrappedInstance] = newValue'),
      );
    });

    test('Throwing and async getters keep their effects', () {
      final output = transform([
        subscript(
          'Foo::s1',
          [param('index', intType, label: 'throwing')],
          throws: true,
          hasSetter: false,
        ),
        subscript(
          'Foo::s2',
          [param('index', intType, label: 'async')],
          async: true,
          hasSetter: false,
        ),
      ]);
      expect(
        output,
        contains('''
  @objc public func getValue(throwing index: Int) throws -> String {
    return try wrappedInstance[throwing: index]
  }
'''),
      );
      expect(
        output,
        contains('''
  @objc public func getValue1(async index: Int) async -> String {
    return await wrappedInstance[async: index]
  }
'''),
      );
      expect(output, isNot(contains('setValue')));
    });
  });
}
