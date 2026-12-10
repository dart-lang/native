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

void main() {
  // Regression test for https://github.com/dart-lang/native/issues/3955.
  for (final (name, wildcard) in [
    ('extends', Wildcard(extendsBound: TypeVar(name: 'T'))),
    ('super', Wildcard(superBound: TypeVar(name: 'T'))),
  ]) {
    test('Inherited interface method with a wildcard $name bound', () async {
      // interface Base<T> { void take(Base<? extends T> other); }
      // abstract class A implements Base<String> {}
      final base = ClassDecl(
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
                type: DeclaredType(binaryName: 'Base', params: [wildcard]),
              ),
            ],
          ),
        ],
      );
      final a = ClassDecl(
        binaryName: 'A',
        declKind: DeclKind.classKind,
        modifiers: {'abstract'},
        interfaces: [
          DeclaredType(
            binaryName: 'Base',
            params: [DeclaredType(binaryName: 'java.lang.String')],
          ),
        ],
      );
      // A is linked before Base.
      await link(Classes({'A': a, 'Base': base}));

      final moved = a.methods.single;
      final otherType = moved.params.single.type as DeclaredType;
      final bound = otherType.params.single as Wildcard;
      expect(
        (bound.extendsBound ?? bound.superBound)!.name,
        'java.lang.String',
      );
    });
  }
}
