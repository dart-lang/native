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
  }) => SubscriptDeclaration(
    id: id,
    source: null,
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
    test('Single Int param stays an @objc subscript', () {
      final output = transform([
        subscript('Foo::s1', [param('index', intType)]),
      ]);
      expect(
        output,
        contains('''
  @objc public subscript(_ index: Int) -> String {
    get {
      let result = wrappedInstance[index]
      return result
    }
    set {
      wrappedInstance[index] = newValue
    }
  }
'''),
      );
      expect(output, isNot(contains('getValue')));
    });

    test('Getter only subscript has no setter block', () {
      final output = transform([
        subscript('Foo::s1', [param('index', intType)], hasSetter: false),
      ]);
      expect(output, contains('@objc public subscript(_ index: Int)'));
      expect(output, isNot(contains('set {')));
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
  @objc public func getValue(async index: Int) async -> String {
    return await wrappedInstance[async: index]
  }
'''),
      );
      expect(output, isNot(contains('setValue')));
    });
  });
}
