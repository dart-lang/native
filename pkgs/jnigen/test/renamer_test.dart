// Copyright (c) 2024, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'package:jnigen/jnigen.dart'
    show DartOutput, Input, JniGenerator, Output, OutputStructure;
import 'package:jnigen/src/bindings/linker.dart';
import 'package:jnigen/src/bindings/renamer.dart';
import 'package:jnigen/src/elements/elements.dart';
import 'package:test/test.dart';

extension on Iterable<ClassMember> {
  List<String> get finalNames => map((c) => c.finalName).toList();
}

extension on Iterable<Method> {
  List<String> get namesAndPropertyKinds => map((m) => switch (m.methodKind) {
        MethodKind.normal => m.finalName,
        MethodKind.getter => 'get ${m.finalName}',
        MethodKind.setter => 'set ${m.finalName}',
      }).toList();
}

Future<void> rename(
  Classes classes, {
  OutputStructure structure = OutputStructure.singleFile,
}) async {
  final config = JniGenerator(
    input: Input(classes: []),
    output: Output(
      dart: DartOutput(
        path: structure == OutputStructure.singleFile
            ? Uri.file('test.dart')
            : Uri.directory('test_output/'),
        structure: structure,
      ),
    ),
  );
  await classes.accept(Linker(config));
  classes.accept(Renamer(config));
}

void main() {
  for (final shadowed in ['S', 'T']) {
    test('Nested class shadows outer type parameter $shadowed', () async {
      final retained = shadowed == 'S' ? 'T' : 'S';
      final outer = ClassDecl(
        binaryName: 'Outer',
        declKind: DeclKind.classKind,
        typeParams: [TypeParam(name: 'S'), TypeParam(name: 'T')],
      );
      final inner = ClassDecl(
        binaryName: r'Outer$Inner',
        outerClassBinaryName: 'Outer',
        declKind: DeclKind.classKind,
        typeParams: [TypeParam(name: shadowed)],
        fields: [
          Field(name: 'retained', type: TypeVar(name: retained)),
          Field(name: 'shadowed', type: TypeVar(name: shadowed)),
        ],
        methods: [
          Method(
              name: '<init>',
              returnType: PrimitiveType.fromJson({'name': 'void'})),
        ],
      );
      await rename(Classes({outer.binaryName: outer, inner.binaryName: inner}));

      expect(
          inner.allTypeParams.map((param) => param.name), [retained, shadowed]);
      expect(
          (inner.fields.first.type as TypeVar).origin,
          same(
              outer.typeParams.singleWhere((param) => param.name == retained)));
      expect((inner.fields[1].type as TypeVar).origin,
          same(inner.typeParams.single));
      final outerArgument =
          inner.methods.single.params.first.type as DeclaredType;
      expect(outerArgument.params, hasLength(2));
      for (var i = 0; i < outer.typeParams.length; i++) {
        final param = outer.typeParams[i];
        final argument = outerArgument.params[i];
        if (param.name == shadowed) {
          expect(argument, isA<DeclaredType>());
          expect((argument as DeclaredType).classDecl.isObject, isTrue);
        } else {
          expect((argument as TypeVar).origin, same(param));
        }
      }
    });
  }

  test('Recursive superclass linking preserves child parameter bounds',
      () async {
    final parent = ClassDecl(
      binaryName: 'Parent',
      declKind: DeclKind.classKind,
      typeParams: [
        TypeParam(
            name: 'T', bounds: [DeclaredType(binaryName: 'java.lang.Number')])
      ],
    );
    final childParam = TypeParam(
        name: 'T', bounds: [DeclaredType(binaryName: 'java.lang.Integer')]);
    final child = ClassDecl(
      binaryName: 'Child',
      declKind: DeclKind.classKind,
      typeParams: [childParam],
      superclass:
          DeclaredType(binaryName: 'Parent', params: [TypeVar(name: 'T')]),
      fields: [Field(name: 'value', type: TypeVar(name: 'T'))],
      methods: [Method(name: 'value', returnType: TypeVar(name: 'T'))],
    );
    await rename(Classes({'Child': child, 'Parent': parent}));

    expect((child.fields.single.type as TypeVar).origin, same(childParam));
    expect(
        (child.methods.single.returnType as TypeVar).origin, same(childParam));
    expect(child.methods.single.descriptor, '()Ljava/lang/Integer;');
  });

  test('ASM constructor keeps enclosing and method scopes separate', () async {
    final outer = ClassDecl(
        binaryName: 'Outer',
        declKind: DeclKind.classKind,
        typeParams: [TypeParam(name: 'T'), TypeParam(name: 'S')]);
    final ctorParam = TypeParam(name: 'S');
    final ctor = Method(
        name: '<init>',
        descriptor: '(LOuter;Ljava/lang/Object;)V',
        returnType: PrimitiveType.fromJson({'name': 'void'}),
        typeParams: [
          ctorParam
        ],
        params: [
          Param(name: 'outer', type: DeclaredType(binaryName: 'Outer')),
          Param(name: 's', type: TypeVar(name: 'S'))
        ]);
    final inner = ClassDecl(
        binaryName: r'Outer$Inner',
        outerClassBinaryName: 'Outer',
        declKind: DeclKind.classKind,
        typeParams: [TypeParam(name: 'T')],
        methods: [ctor]);
    await rename(Classes({inner.binaryName: inner, outer.binaryName: outer}));

    expect(ctor.params, hasLength(2));
    expect(ctor.params.first.name, r'$outerClass');
    final owner = ctor.params.first.type as DeclaredType;
    expect((owner.params.last as TypeVar).origin, same(outer.typeParams.last));
    expect((ctor.params.last.type as TypeVar).origin, same(ctorParam));
  });

  // Java 16 and later allow static methods in inner classes.
  for (final descriptor in [null, '(Ljava/lang/Object;)Ljava/lang/Object;']) {
    final backend = descriptor == null ? 'Doclet' : 'ASM';
    test('$backend static method of an inner class has no enclosing instance',
        () async {
      final outer = ClassDecl(
          binaryName: 'Outer',
          declKind: DeclKind.classKind,
          typeParams: [TypeParam(name: 'T')]);
      final methodParam = TypeParam(name: 'T');
      final echo = Method(
          name: 'echo',
          descriptor: descriptor,
          modifiers: {'public', 'static'},
          returnType: TypeVar(name: 'T'),
          typeParams: [methodParam],
          params: [Param(name: 'value', type: TypeVar(name: 'T'))]);
      final inner = ClassDecl(
          binaryName: r'Outer$Inner',
          outerClassBinaryName: 'Outer',
          declKind: DeclKind.classKind,
          methods: [echo]);
      await rename(Classes({inner.binaryName: inner, outer.binaryName: outer}));

      expect(echo.params.single.name, 'value');
      expect((echo.params.single.type as TypeVar).origin, same(methodParam));
      expect((echo.returnType as TypeVar).origin, same(methodParam));
    });
  }

  test('Each hidden enclosing type argument gets its own Object', () async {
    final outer = ClassDecl(
        binaryName: 'Outer',
        declKind: DeclKind.classKind,
        typeParams: [TypeParam(name: 'T'), TypeParam(name: 'S')]);
    final inner = ClassDecl(
        binaryName: r'Outer$Inner',
        outerClassBinaryName: 'Outer',
        declKind: DeclKind.classKind,
        typeParams: [
          TypeParam(name: 'T'),
          TypeParam(name: 'S')
        ],
        methods: [
          Method(
              name: '<init>',
              returnType: PrimitiveType.fromJson({'name': 'void'}))
        ]);
    await rename(Classes({inner.binaryName: inner, outer.binaryName: outer}));
    final owner = inner.methods.single.params.single.type as DeclaredType;
    expect(owner.params.map((arg) => arg.name),
        ['java.lang.Object', 'java.lang.Object']);
    expect(owner.params.first, isNot(same(owner.params.last)));
    expect(owner.params.first, isNot(same(DeclaredType.object)));
  });

  test('Static nested class starts a new type parameter scope', () async {
    final outer = ClassDecl(
        binaryName: 'Outer',
        declKind: DeclKind.classKind,
        typeParams: [TypeParam(name: 'T'), TypeParam(name: 'S')]);
    final nested = ClassDecl(
        binaryName: r'Outer$StaticInner',
        outerClassBinaryName: 'Outer',
        modifiers: {'static'},
        declKind: DeclKind.classKind,
        typeParams: [TypeParam(name: 'T')]);
    final inner = ClassDecl(
        binaryName: r'Outer$StaticInner$NestedInStatic',
        outerClassBinaryName: nested.binaryName,
        declKind: DeclKind.classKind,
        typeParams: [
          TypeParam(name: 'T')
        ],
        methods: [
          Method(
              name: '<init>',
              returnType: PrimitiveType.fromJson({'name': 'void'}))
        ]);
    await rename(Classes({
      inner.binaryName: inner,
      outer.binaryName: outer,
      nested.binaryName: nested
    }));
    expect(nested.allTypeParams, [same(nested.typeParams.single)]);
    expect(inner.allTypeParams, [same(inner.typeParams.single)]);
    final owner = inner.methods.single.params.single.type as DeclaredType;
    expect(owner.classDecl, same(nested));
    expect(owner.params.single.name, 'java.lang.Object');
  });

  test('Moving an interface method preserves its own generic scope', () async {
    final t = TypeParam(name: 'T');
    final s = TypeParam(name: 'S', bounds: [
      DeclaredType(
          binaryName: 'java.lang.Comparable', params: [TypeVar(name: 'S')])
    ]);
    final u = TypeParam(name: 'U', bounds: [TypeVar(name: 'T')]);
    final echo = Method(
        name: 'echo',
        typeParams: [t, s, u],
        returnType: TypeVar(name: 'T'),
        params: [
          Param(
              name: 'values', type: ArrayType(elementType: TypeVar(name: 'T'))),
          Param(
              name: 'list',
              type: DeclaredType(
                  binaryName: 'java.util.List', params: [TypeVar(name: 'T')])),
        ]);
    final iface = ClassDecl(
        binaryName: 'I',
        declKind: DeclKind.interfaceKind,
        typeParams: [TypeParam(name: 'T')],
        methods: [echo]);
    final impl = ClassDecl(
        binaryName: 'Impl',
        declKind: DeclKind.classKind,
        typeParams: [
          TypeParam(name: 'T'),
          TypeParam(name: r'T$1')
        ],
        interfaces: [
          DeclaredType(
              binaryName: 'I',
              params: [DeclaredType(binaryName: 'java.lang.String')])
        ]);
    await rename(Classes({'Impl': impl, 'I': iface}));
    final moved = impl.methods.single;
    final methodT = moved.typeParams.first;
    expect(methodT.finalName, r'T$2');
    expect((moved.returnType as TypeVar).origin, same(methodT));
    expect(
        ((moved.params.first.type as ArrayType).elementType as TypeVar).origin,
        same(methodT));
    expect(
        ((moved.params.last.type as DeclaredType).params.single as TypeVar)
            .origin,
        same(methodT));
    expect(
        (((moved.typeParams[1].bounds.single as DeclaredType).params.single)
                as TypeVar)
            .origin,
        same(moved.typeParams[1]));
    expect(
        (moved.typeParams.last.bounds.single as TypeVar).origin, same(methodT));
  });

  test('Moving an interface method replaces nested class type variables',
      () async {
    ReferredType typeArgument(Method method) =>
        (method.params.single.type as DeclaredType).params.single;

    final boxParam = TypeParam(name: 'T');
    final box = ClassDecl(
        binaryName: 'Box',
        declKind: DeclKind.interfaceKind,
        typeParams: [
          boxParam
        ],
        methods: [
          Method(
              name: 'putAll',
              returnType: PrimitiveType.fromJson({'name': 'void'}),
              params: [
                Param(
                    name: 'items',
                    type: DeclaredType(
                        binaryName: 'java.util.List',
                        params: [TypeVar(name: 'T')])),
              ]),
          Method(
              name: 'load',
              returnType: DeclaredType(binaryName: 'java.lang.Object'),
              asyncReturnType: TypeVar(name: 'T')),
        ]);
    final renamedParam = TypeParam(name: 'E');
    final renamedBox = ClassDecl(
        binaryName: 'RenamedBox',
        declKind: DeclKind.interfaceKind,
        typeParams: [
          renamedParam
        ],
        interfaces: [
          DeclaredType(binaryName: 'Box', params: [TypeVar(name: 'E')])
        ]);
    final intBox = ClassDecl(
        binaryName: 'IntBox',
        declKind: DeclKind.interfaceKind,
        interfaces: [
          DeclaredType(
              binaryName: 'Box',
              params: [DeclaredType(binaryName: 'java.lang.Integer')])
        ]);
    // RenamedBox is linked before IntBox, so a method copied for one class
    // must not change the method that the next class copies.
    await rename(
        Classes({'Box': box, 'RenamedBox': renamedBox, 'IntBox': intBox}));

    expect((typeArgument(box.methods.first) as TypeVar).origin, same(boxParam));
    expect(
        (box.methods.last.asyncReturnType as TypeVar).origin, same(boxParam));

    final renamedPutAll =
        renamedBox.methods.singleWhere((method) => method.name == 'putAll');
    final renamedLoad =
        renamedBox.methods.singleWhere((method) => method.name == 'load');
    expect((typeArgument(renamedPutAll) as TypeVar).origin, same(renamedParam));
    expect((renamedLoad.asyncReturnType as TypeVar).origin, same(renamedParam));

    final intPutAll =
        intBox.methods.singleWhere((method) => method.name == 'putAll');
    final intLoad =
        intBox.methods.singleWhere((method) => method.name == 'load');
    expect(typeArgument(intPutAll).name, 'java.lang.Integer');
    expect(intLoad.asyncReturnType!.name, 'java.lang.Integer');
  });

  test('Moving an interface method keeps substituted class type variables',
      () async {
    // interface I<X> { <T> T echo(X x, List<X> xs, T t); }
    // class Impl<T> implements I<T> {}
    final echo = Method(
        name: 'echo',
        typeParams: [TypeParam(name: 'T')],
        returnType: TypeVar(name: 'T'),
        params: [
          Param(name: 'x', type: TypeVar(name: 'X')),
          Param(
              name: 'xs',
              type: DeclaredType(
                  binaryName: 'java.util.List', params: [TypeVar(name: 'X')])),
          Param(name: 't', type: TypeVar(name: 'T')),
        ]);
    final iface = ClassDecl(
        binaryName: 'I',
        declKind: DeclKind.interfaceKind,
        typeParams: [TypeParam(name: 'X')],
        methods: [echo]);
    final implT = TypeParam(name: 'T');
    final impl = ClassDecl(
        binaryName: 'Impl',
        declKind: DeclKind.classKind,
        typeParams: [
          implT
        ],
        interfaces: [
          DeclaredType(binaryName: 'I', params: [TypeVar(name: 'T')])
        ]);
    await rename(Classes({'Impl': impl, 'I': iface}));

    final moved = impl.methods.single;
    final methodT = moved.typeParams.single;
    expect(methodT.finalName, r'T$1');
    // x and xs use the T of Impl, not the T of echo.
    expect((moved.params[0].type as TypeVar).origin, same(implT));
    expect(
        ((moved.params[1].type as DeclaredType).params.single as TypeVar)
            .origin,
        same(implT));
    expect((moved.params[2].type as TypeVar).origin, same(methodT));
    expect((moved.returnType as TypeVar).origin, same(methodT));
  });

  test('Suspend return type with a dependent class type parameter bound',
      () async {
    // class Foo<S : Any, T : S> { suspend fun get(): T }
    final s = TypeParam(name: 'S', bounds: [
      DeclaredType(
          binaryName: 'java.lang.Object', annotations: [Annotation.nonNull])
    ]);
    final t = TypeParam(name: 'T', bounds: [TypeVar(name: 'S')]);
    final get = Method(
        name: 'get',
        returnType: DeclaredType(binaryName: 'java.lang.Object'),
        asyncReturnType: TypeVar(name: 'T'));
    final foo = ClassDecl(
        binaryName: 'Foo',
        declKind: DeclKind.classKind,
        typeParams: [s, t],
        methods: [get]);
    await rename(Classes({'Foo': foo}));

    expect((get.asyncReturnType as TypeVar).origin, same(t));
    expect(get.returnType.hasNonNull, isTrue);
  });

  test('Method type parameters keep other declared names available', () async {
    final method = Method(
      name: 'echo',
      typeParams: [TypeParam(name: 'T'), TypeParam(name: r'T$1')],
      returnType: TypeVar(name: 'T'),
    );
    final outer = ClassDecl(
      binaryName: 'Outer',
      declKind: DeclKind.classKind,
      typeParams: [TypeParam(name: 'T')],
      methods: [method],
    );
    await rename(Classes({outer.binaryName: outer}));

    expect(outer.typeParams.single.finalName, 'T');
    expect(method.typeParams.map((param) => param.finalName), [r'T$2', r'T$1']);
    expect(
        (method.returnType as TypeVar).origin, same(method.typeParams.first));
  });

  test('Overloading elements that end with a number', () async {
    final classes = Classes({
      'Foo': ClassDecl(
        binaryName: 'Foo',
        declKind: DeclKind.classKind,
        superclass: DeclaredType.object,
        methods: [
          Method(name: 'foo', returnType: DeclaredType.object),
          Method(name: 'foo', returnType: DeclaredType.object),
          Method(name: 'foo', returnType: DeclaredType.object),
          Method(name: 'foo1', returnType: DeclaredType.object),
          Method(name: 'foo1', returnType: DeclaredType.object),
          Method(name: 'foo1', returnType: DeclaredType.object),
        ],
      ),
      'x.Foo': ClassDecl(
        binaryName: 'x.Foo',
        declKind: DeclKind.classKind,
        superclass: DeclaredType.object,
        methods: [
          Method(name: 'foo', returnType: DeclaredType.object),
          Method(name: 'foo', returnType: DeclaredType.object),
          Method(name: 'foo1', returnType: DeclaredType.object),
          Method(name: 'foo1', returnType: DeclaredType.object),
        ],
        fields: [
          Field(name: 'foo', type: DeclaredType.object),
          Field(name: 'foo1', type: DeclaredType.object),
        ],
      ),
      'y.Foo': ClassDecl(
        binaryName: 'y.Foo',
        declKind: DeclKind.classKind,
        superclass: DeclaredType.object,
      ),
      'Foo1': ClassDecl(
        binaryName: 'Foo1',
        declKind: DeclKind.classKind,
        superclass: DeclaredType.object,
      ),
      'x.Foo1': ClassDecl(
        binaryName: 'x.Foo1',
        declKind: DeclKind.classKind,
        superclass: DeclaredType.object,
      ),
      'y.Foo1': ClassDecl(
        binaryName: 'y.Foo1',
        declKind: DeclKind.classKind,
        superclass: DeclaredType.object,
      ),
    });
    await rename(classes);

    final renamedClasses = classes.decls.values.finalNames;
    expect(renamedClasses, [
      'Foo',
      r'Foo$1',
      r'Foo$2',
      'Foo1',
      r'Foo1$1',
      r'Foo1$2',
    ]);

    final renamedMethods = classes.decls['Foo']!.methods.finalNames;
    expect(renamedMethods, [
      'foo',
      r'foo$1',
      r'foo$2',
      'foo1',
      r'foo1$1',
      r'foo1$2',
    ]);

    final renamedFields = classes.decls['x.Foo']!.fields.finalNames;
    // Fields are renamed before methods. So they always keep their original
    // name (if not renamed for a different reason).
    expect(renamedFields, [
      'foo',
      'foo1',
    ]);
    final xFooMethods = classes.decls['x.Foo']!.methods.finalNames;
    expect(xFooMethods, [
      r'foo$1',
      r'foo$2',
      r'foo1$1',
      r'foo1$2',
    ]);
  });

  test('Field with the same name as inherited method gets renamed', () async {
    final classes = Classes({
      'Player': ClassDecl(
        binaryName: 'Player',
        declKind: DeclKind.classKind,
        superclass: DeclaredType.object,
        methods: [
          Method(name: 'duck', returnType: DeclaredType.object),
        ],
      ),
      'DuckOwningPlayer': ClassDecl(
        binaryName: 'DuckOwningPlayer',
        declKind: DeclKind.classKind,
        superclass: DeclaredType(binaryName: 'Player'),
        fields: [
          Field(name: 'duck', type: DeclaredType.object),
        ],
      ),
    });
    await rename(classes);

    final renamedMethods = classes.decls['Player']!.methods.finalNames;
    expect(renamedMethods, ['duck']);
    final renamedFields = classes.decls['DuckOwningPlayer']!.fields.finalNames;
    expect(renamedFields, [r'duck$1']);
  });

  test('Keywords in names', () async {
    final classes = Classes({
      'Foo': ClassDecl(
        binaryName: 'Foo',
        declKind: DeclKind.classKind,
        superclass: DeclaredType.object,
        methods: [
          Method(name: 'yield', returnType: DeclaredType.object),
          Method(name: 'const', returnType: DeclaredType.object),
          Method(name: 'const', returnType: DeclaredType.object),
        ],
        fields: [
          Field(name: 'const', type: DeclaredType.object),
        ],
      ),
      'Function': ClassDecl(
        binaryName: 'Function',
        declKind: DeclKind.classKind,
        superclass: DeclaredType.object,
      ),
    });
    await rename(classes);

    final renamedMethods = classes.decls['Foo']!.methods.finalNames;
    expect(renamedMethods, [r'yield$', r'const$1', r'const$2']);
    final renamedFields = classes.decls['Foo']!.fields.finalNames;

    expect(renamedFields, [r'const$']);
    final renamedClasses = classes.decls.values.finalNames;
    expect(renamedClasses, ['Foo', r'Function$']);
  });

  test('Names with existing dollar signs', () async {
    final classes = Classes({
      'Foo': ClassDecl(
        binaryName: 'Foo',
        declKind: DeclKind.classKind,
        superclass: DeclaredType.object,
        methods: [
          Method(name: 'foo', returnType: DeclaredType.object),
          Method(name: 'foo', returnType: DeclaredType.object),
          Method(name: r'foo$1', returnType: DeclaredType.object),
          Method(
              name: r'$$Many$Dollar$$Signs$', returnType: DeclaredType.object),
          Method(name: 'alsoAField', returnType: DeclaredType.object),
          Method(name: 'alsoAField', returnType: DeclaredType.object),
        ],
        fields: [
          Field(name: r'alsoAField', type: DeclaredType.object),
          Field(name: r'alsoAField$1', type: DeclaredType.object),
        ],
      ),
    });
    await rename(classes);

    final renamedMethods = classes.decls['Foo']!.methods.finalNames;
    expect(renamedMethods, [
      'foo',
      r'foo$1',
      r'foo$$1',
      r'$$$$Many$$Dollar$$$$Signs$$',
      r'alsoAField$1',
      r'alsoAField$2',
    ]);

    final renamedFields = classes.decls['Foo']!.fields.finalNames;
    expect(renamedFields, [
      'alsoAField',
      r'alsoAField$$1',
    ]);
  });

  test('Names that start with underscores', () async {
    final classes = Classes({
      '_Foo': ClassDecl(
        binaryName: '_Foo',
        declKind: DeclKind.classKind,
        superclass: DeclaredType.object,
        methods: [
          Method(name: '_foo', returnType: DeclaredType.object),
        ],
        fields: [
          Field(name: '_bar', type: DeclaredType.object),
        ],
      ),
    });
    await rename(classes);

    final renamedMethods = classes.decls['_Foo']!.methods.finalNames;
    expect(renamedMethods, [r'$_foo']);
    final renamedFields = classes.decls['_Foo']!.fields.finalNames;
    expect(renamedFields, [r'$_bar']);
    final renamedClasses = classes.decls.values.finalNames;
    expect(renamedClasses, [r'$_Foo']);
  });

  test('Combination of underscore, dollar signs, and overloading', () async {
    // TODO(https://github.com/dart-lang/native/issues/1544): Test class names
    // containing dollar signs.
    final classes = Classes({
      r'_Foo$': ClassDecl(
        binaryName: r'_Foo$',
        declKind: DeclKind.classKind,
        superclass: DeclaredType.object,
        methods: [
          Method(name: r'_foo$', returnType: DeclaredType.object),
          Method(name: r'_foo$', returnType: DeclaredType.object),
        ],
        fields: [
          Field(name: r'_foo$', type: DeclaredType.object),
        ],
      ),
    });
    await rename(classes);

    final renamedMethods = classes.decls[r'_Foo$']!.methods.finalNames;
    expect(renamedMethods, [r'$_foo$$$1', r'$_foo$$$2']);
    final renamedFields = classes.decls[r'_Foo$']!.fields.finalNames;
    expect(renamedFields, [r'$_foo$$']);
  });

  test('Interface implementation methods', () async {
    final classes = Classes({
      'MyInterface': ClassDecl(
        binaryName: 'MyInterface',
        declKind: DeclKind.interfaceKind,
        superclass: DeclaredType.object,
        methods: [
          Method(name: 'implement', returnType: DeclaredType.object),
          Method(name: 'implementIn', returnType: DeclaredType.object),
        ],
      ),
      'MyClass': ClassDecl(
        binaryName: 'MyClass',
        declKind: DeclKind.classKind,
        superclass: DeclaredType.object,
        methods: [
          Method(name: 'implement', returnType: DeclaredType.object),
          Method(name: 'implementIn', returnType: DeclaredType.object),
        ],
      ),
    });
    await rename(classes);

    final interfaceRenamedMethods =
        classes.decls['MyInterface']!.methods.finalNames;
    expect(interfaceRenamedMethods, [r'implement$1', r'implementIn$1']);
    final classRenamedMethods = classes.decls['MyClass']!.methods.finalNames;
    expect(classRenamedMethods, [r'implement', r'implementIn']);
  });

  test('Interface mixin names', () async {
    final classes = Classes({
      'Foo': ClassDecl(
        binaryName: 'Foo',
        declKind: DeclKind.interfaceKind,
        superclass: DeclaredType.object,
      ),
      'Bar': ClassDecl(
        binaryName: 'Bar',
        declKind: DeclKind.interfaceKind,
        superclass: DeclaredType.object,
      )..userDefinedInterfaceMixinName = 'Foo',
      'Baz': ClassDecl(
        binaryName: 'Baz',
        declKind: DeclKind.interfaceKind,
        superclass: DeclaredType.object,
      )..userDefinedInterfaceMixinName = 'class',
    });

    await rename(classes);

    expect(classes.decls['Foo']!.finalInterfaceMixinName, r'$Foo');
    expect(classes.decls['Bar']!.finalInterfaceMixinName, r'Foo$1');
    expect(classes.decls['Baz']!.finalInterfaceMixinName, r'class$');
  });

  test('Interface mixin name preprocessing', () async {
    final classes = Classes({
      'Foo': ClassDecl(
        binaryName: 'Foo',
        declKind: DeclKind.interfaceKind,
        superclass: DeclaredType.object,
      )..userDefinedInterfaceMixinName = r'_Foo$',
    });

    await rename(classes);

    expect(
      classes.decls['Foo']!.finalInterfaceMixinName,
      r'$_Foo$$',
    );
  });

  test('Interface mixin name conflicts in package structure', () async {
    final classes = Classes({
      'Foo': ClassDecl(
        binaryName: 'Foo',
        declKind: DeclKind.interfaceKind,
        superclass: DeclaredType.object,
      )..userDefinedInterfaceMixinName = 'Foo',
    });

    await rename(
      classes,
      structure: OutputStructure.packageStructure,
    );

    expect(classes.decls['Foo']!.finalName, 'Foo');
    expect(classes.decls['Foo']!.finalInterfaceMixinName, r'Foo$1');
  });

  test('Inner classes vs classes with dollar signs', () async {
    final classes = Classes({
      'Outer': ClassDecl(
        binaryName: 'Outer',
        declKind: DeclKind.classKind,
        superclass: DeclaredType.object,
        methods: [],
      ),
      r'Outer$Inner': ClassDecl(
        binaryName: r'Outer$Inner',
        declKind: DeclKind.classKind,
        superclass: DeclaredType.object,
        methods: [],
        outerClassBinaryName: 'Outer',
      ),
      r'Outer$Inner$Innermost': ClassDecl(
        binaryName: r'Outer$Inner$Innermost',
        declKind: DeclKind.classKind,
        superclass: DeclaredType.object,
        methods: [],
        outerClassBinaryName: r'Outer$Inner',
      ),
      r'Outer$With$Many$Dollarsigns': ClassDecl(
        binaryName: r'Outer$With$Many$Dollarsigns',
        declKind: DeclKind.classKind,
        superclass: DeclaredType.object,
        methods: [],
      ),
    });
    await rename(classes);
    expect(classes.decls['Outer']!.finalName, 'Outer');
    expect(classes.decls[r'Outer$Inner']!.finalName, r'Outer$Inner');
    expect(classes.decls[r'Outer$Inner$Innermost']!.finalName,
        r'Outer$Inner$Innermost');
    expect(classes.decls[r'Outer$With$Many$Dollarsigns']!.finalName,
        r'Outer$$With$$Many$$Dollarsigns');
  });

  test('Class getters and setters', () async {
    final void_ = PrimitiveType.fromJson({'name': 'void'});
    final bool_ = PrimitiveType.fromJson({'name': 'boolean'});
    final int_ = PrimitiveType.fromJson({'name': 'int'});
    final double_ = PrimitiveType.fromJson({'name': 'double'});
    final listOfObject = DeclaredType(
      binaryName: 'java.util.List',
      params: [DeclaredType.object],
    );
    final listOfString = DeclaredType(
      binaryName: 'java.util.List',
      params: [DeclaredType(binaryName: 'java.lang.String')],
    );

    final classes = Classes({
      'Foo': ClassDecl(
        binaryName: 'Foo',
        declKind: DeclKind.classKind,
        superclass: DeclaredType.object,
        methods: [
          // Normal getter and setter. Transformed.
          Method(name: 'getPropA', returnType: DeclaredType.object),
          Method(name: 'setPropB', returnType: void_, params: [
            Param(name: 'value', type: DeclaredType.object),
          ]),
          Method(name: 'isPropA', returnType: bool_),

          // Followed by a lower case letter. Not transformed.
          Method(name: 'gettingThings', returnType: DeclaredType.object),
          Method(name: 'settingThings', returnType: void_, params: [
            Param(name: 'value', type: DeclaredType.object),
          ]),
          Method(name: 'isomorphic', returnType: bool_),

          // Followed by a number. Not transformed.
          Method(name: 'get123', returnType: DeclaredType.object),
          Method(name: 'set123', returnType: void_, params: [
            Param(name: 'value', type: DeclaredType.object),
          ]),
          Method(name: 'is123', returnType: bool_),

          // Wrong number of params. Not transformed.
          Method(
              name: 'getPropWithParam',
              returnType: DeclaredType.object,
              params: [
                Param(name: 'value', type: DeclaredType.object),
              ]),
          Method(name: 'setPropWithTwoParams', returnType: void_, params: [
            Param(name: 'value', type: DeclaredType.object),
            Param(name: 'value2', type: DeclaredType.object),
          ]),
          Method(name: 'setPropWithNoParams', returnType: void_),
          Method(name: 'isPropWithParam', returnType: bool_, params: [
            Param(name: 'value', type: DeclaredType.object),
          ]),

          // Wrong return types. Not transformed.
          Method(name: 'getPropWrongReturn', returnType: void_),
          Method(
              name: 'setPropWrongReturn',
              returnType: DeclaredType.object,
              params: [
                Param(name: 'value', type: DeclaredType.object),
              ]),
          Method(name: 'isPropWrongReturn', returnType: DeclaredType.object),

          // With type params. Not transformed.
          Method(
              name: 'getPropWithTypeParams',
              returnType: DeclaredType.object,
              typeParams: [TypeParam(name: 'T')]),
          Method(
            name: 'setPropWithTypeParams',
            returnType: void_,
            params: [
              Param(name: 'value', type: DeclaredType.object),
            ],
            typeParams: [TypeParam(name: 'T')],
          ),
          Method(
            name: 'isPropWithTypeParams',
            returnType: bool_,
            typeParams: [TypeParam(name: 'T')],
          ),

          // Async. Not transformed.
          Method(
              name: 'getPropAsync',
              returnType: DeclaredType.object,
              asyncReturnType: DeclaredType.object),
          Method(
            name: 'setPropAsync',
            returnType: void_,
            params: [
              Param(name: 'value', type: DeclaredType.object),
            ],
            asyncReturnType: DeclaredType.object,
          ),
          Method(
            name: 'isPropAsync',
            returnType: bool_,
            asyncReturnType: DeclaredType.object,
          ),

          // Getter and setter with same name. Transformed and deduped.
          Method(name: 'getPropC', returnType: DeclaredType.object),
          Method(name: 'setPropC', returnType: void_, params: [
            Param(name: 'value', type: DeclaredType.object),
          ]),

          // Overloaded and setter with same name. Transformed and deduped by
          // type.
          Method(name: 'getPropD', returnType: DeclaredType.object),
          Method(name: 'getPropD', returnType: int_),
          Method(name: 'getPropD', returnType: double_),
          Method(name: 'setPropD', returnType: void_, params: [
            Param(name: 'value', type: DeclaredType.object),
          ]),
          Method(name: 'setPropD', returnType: void_, params: [
            Param(name: 'value', type: double_),
          ]),
          Method(name: 'setPropD', returnType: void_, params: [
            Param(name: 'value', type: int_),
          ]),

          // Setter and getter with same name, but slightly different types.
          // Transformed, but not deduped by type.
          Method(name: 'getPropE', returnType: listOfObject),
          Method(name: 'setPropE', returnType: void_, params: [
            Param(name: 'value', type: listOfString),
          ]),
        ],
      ),
    });
    await rename(classes);

    final renamedMethods = classes.decls['Foo']!.methods.namesAndPropertyKinds;
    expect(renamedMethods, [
      r'get propA',
      r'set propB',
      r'get isPropA',
      r'gettingThings',
      r'settingThings',
      r'isomorphic',
      r'get123',
      r'set123',
      r'is123',
      r'getPropWithParam',
      r'setPropWithTwoParams',
      r'setPropWithNoParams',
      r'isPropWithParam',
      r'getPropWrongReturn',
      r'setPropWrongReturn',
      r'isPropWrongReturn',
      r'getPropWithTypeParams',
      r'setPropWithTypeParams',
      r'isPropWithTypeParams',
      r'getPropAsync',
      r'setPropAsync',
      r'isPropAsync',
      r'get propC',
      r'set propC',
      r'get propD',
      r'get propD$1',
      r'get propD$2',
      r'set propD',
      r'set propD$2',
      r'set propD$1',
      r'get propE',
      r'set propE$1',
    ]);
  });

  test('Interface getters and setters', () async {
    final void_ = PrimitiveType.fromJson({'name': 'void'});
    final bool_ = PrimitiveType.fromJson({'name': 'boolean'});

    final classes = Classes({
      'Foo': ClassDecl(
        binaryName: 'Foo',
        declKind: DeclKind.interfaceKind,
        superclass: DeclaredType.object,
        methods: [
          // Normal getter and setter. Not transformed, because this is an
          // interface.
          Method(name: 'getPropA', returnType: DeclaredType.object),
          Method(name: 'setPropB', returnType: void_, params: [
            Param(name: 'value', type: DeclaredType.object),
          ]),
          Method(name: 'isPropA', returnType: bool_),
        ],
      ),
    });
    await rename(classes);

    final renamedMethods = classes.decls['Foo']!.methods.namesAndPropertyKinds;
    expect(renamedMethods, [
      r'getPropA',
      r'setPropB',
      r'isPropA',
    ]);
  });
}
