// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'package:jnigen/jnigen.dart'
    show DartOutput, Input, JniGenerator, Output, OutputStructure;
import 'package:jnigen/src/bindings/linker.dart';
import 'package:jnigen/src/elements/elements.dart';
import 'package:test/test.dart';

Future<void> link(Classes classes) async {
  final config = JniGenerator(
    input: Input(classes: []),
    output: Output(
      dart: DartOutput(
        path: Uri.file('test.dart'),
        structure: OutputStructure.singleFile,
      ),
    ),
  );
  await classes.accept(Linker(config));
}

// interface Base<T> { void take(Base<typeArg> other); }
ClassDecl baseInterface(ReferredType typeArg) {
  return ClassDecl(
    binaryName: 'Base',
    declKind: DeclKind.interfaceKind,
    typeParams: [TypeParam(name: 'T')],
    methods: [
      Method(
        name: 'take',
        returnType: PrimitiveType.fromJson({'name': 'void'}),
        params: [
          Param(
            name: 'other',
            type: DeclaredType(binaryName: 'Base', params: [typeArg]),
          ),
        ],
      ),
    ],
  );
}

// abstract class name implements Base<typeArg> {}
ClassDecl implementer(String name, String typeArg) {
  return ClassDecl(
    binaryName: name,
    declKind: DeclKind.classKind,
    modifiers: {'abstract'},
    interfaces: [
      DeclaredType(
        binaryName: 'Base',
        params: [DeclaredType(binaryName: typeArg)],
      ),
    ],
  );
}

// The type argument of the parameter of `take`.
ReferredType typeArgOf(ClassDecl decl) {
  final paramType = decl.methods.single.params.single.type as DeclaredType;
  return paramType.params.single;
}

void main() {
  test('Inherited interface method with a type variable', () async {
    final base = baseInterface(TypeVar(name: 'T'));
    final a = implementer('A', 'java.lang.String');
    final b = implementer('B', 'java.lang.Integer');
    // A and B are linked before Base.
    await link(Classes({'A': a, 'B': b, 'Base': base}));

    expect(typeArgOf(a).name, 'java.lang.String');
    expect(typeArgOf(b).name, 'java.lang.Integer');
    // The method in Base is not changed.
    expect(typeArgOf(base), isA<TypeVar>());
    expect(typeArgOf(base).name, 'T');
  });

  // Regression tests for https://github.com/dart-lang/native/issues/3955.
  test('Inherited interface method with a wildcard extends bound', () async {
    final base = baseInterface(Wildcard(extendsBound: TypeVar(name: 'T')));
    final a = implementer('A', 'java.lang.String');
    final b = implementer('B', 'java.lang.Integer');
    await link(Classes({'A': a, 'B': b, 'Base': base}));

    final inA = typeArgOf(a) as Wildcard;
    expect(inA.extendsBound!.name, 'java.lang.String');
    expect(inA.superBound, isNull);

    final inB = typeArgOf(b) as Wildcard;
    expect(inB.extendsBound!.name, 'java.lang.Integer');
    expect(inB.superBound, isNull);

    final inBase = typeArgOf(base) as Wildcard;
    expect(inBase.extendsBound, isA<TypeVar>());
    expect(inBase.extendsBound!.name, 'T');
  });

  test('Inherited interface method with a wildcard super bound', () async {
    final base = baseInterface(Wildcard(superBound: TypeVar(name: 'T')));
    final a = implementer('A', 'java.lang.String');
    final b = implementer('B', 'java.lang.Integer');
    await link(Classes({'A': a, 'B': b, 'Base': base}));

    final inA = typeArgOf(a) as Wildcard;
    expect(inA.superBound!.name, 'java.lang.String');
    expect(inA.extendsBound, isNull);

    final inB = typeArgOf(b) as Wildcard;
    expect(inB.superBound!.name, 'java.lang.Integer');
    expect(inB.extendsBound, isNull);

    final inBase = typeArgOf(base) as Wildcard;
    expect(inBase.superBound, isA<TypeVar>());
    expect(inBase.superBound!.name, 'T');
  });

  test('Inherited interface method with nested wildcards', () async {
    // interface Base<T> { void take(Base<? extends Base<? extends T>> other); }
    final base = baseInterface(
      Wildcard(
        extendsBound: DeclaredType(
          binaryName: 'Base',
          params: [Wildcard(extendsBound: TypeVar(name: 'T'))],
        ),
      ),
    );
    final a = implementer('A', 'java.lang.String');
    await link(Classes({'A': a, 'Base': base}));

    Wildcard innerWildcard(ClassDecl decl) {
      final outer = typeArgOf(decl) as Wildcard;
      return (outer.extendsBound as DeclaredType).params.single as Wildcard;
    }

    expect(innerWildcard(a).extendsBound!.name, 'java.lang.String');
    expect(innerWildcard(base).extendsBound, isA<TypeVar>());
    expect(innerWildcard(base).extendsBound!.name, 'T');
  });
}
