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

  test('Interface with generateInterfaceImplementations disabled', () async {
    final void_ = PrimitiveType.fromJson({'name': 'void'});
    final bool_ = PrimitiveType.fromJson({'name': 'boolean'});

    final classes = Classes({
      'Foo': ClassDecl(
        binaryName: 'Foo',
        declKind: DeclKind.interfaceKind,
        generateInterfaceImplementations: false,
        superclass: DeclaredType.object,
        methods: [
          Method(name: 'implement', returnType: DeclaredType.object),
          Method(name: 'implementIn', returnType: DeclaredType.object),
          Method(name: 'getPropA', returnType: DeclaredType.object),
          Method(name: 'setPropB', returnType: void_, params: [
            Param(name: 'value', type: DeclaredType.object),
          ]),
          Method(name: 'isPropA', returnType: bool_),
        ],
      ),
      'Bar': ClassDecl(
        binaryName: 'Bar',
        declKind: DeclKind.interfaceKind,
        generateInterfaceImplementations: false,
        superclass: DeclaredType.object,
      )..userDefinedInterfaceMixinName = 'CustomMixin',
      // Should not collide with Bar's unreserved `CustomMixin`.
      'Baz': ClassDecl(
        binaryName: 'Baz',
        declKind: DeclKind.interfaceKind,
        superclass: DeclaredType.object,
      )..userDefinedInterfaceMixinName = 'CustomMixin',
      // Also verify a regular class named after an unreserved mixin does not
      // collide.
      'Qux': ClassDecl(
        binaryName: 'Qux',
        declKind: DeclKind.interfaceKind,
        generateInterfaceImplementations: false,
        superclass: DeclaredType.object,
      )..userDefinedInterfaceMixinName = 'SharedName',
      'SharedName': ClassDecl(
        binaryName: 'SharedName',
        declKind: DeclKind.classKind,
        superclass: DeclaredType.object,
      ),
    });

    await rename(classes);

    expect(
      classes.decls['Foo']!.methods.namesAndPropertyKinds,
      [
        'implement',
        'implementIn',
        'getPropA',
        'setPropB',
        'isPropA',
      ],
    );
    expect(
      () => classes.decls['Foo']!.finalInterfaceMixinName,
      throwsA(isA<Error>()),
    );
    expect(
      () => classes.decls['Bar']!.finalInterfaceMixinName,
      throwsA(isA<Error>()),
    );
    expect(classes.decls['Baz']!.finalInterfaceMixinName, 'CustomMixin');
    expect(classes.decls['SharedName']!.finalName, 'SharedName');
  });
}
