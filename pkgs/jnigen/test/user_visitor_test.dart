// Copyright (c) 2024, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';

import 'package:jnigen/jnigen.dart';
import 'package:jnigen/src/bindings/dart_generator.dart';
import 'package:jnigen/src/bindings/linker.dart';
import 'package:jnigen/src/bindings/renamer.dart';
import 'package:jnigen/src/elements/elements.dart' as ast;
import 'package:jnigen/src/util/dart_executable.dart';
import 'package:test/test.dart';

import 'test_util/test_util.dart';

extension on Iterable<ast.Method> {
  List<bool> get isIncludedValues =>
      map((c) => c.userDefinedIsIncluded).toList();
}

extension on Iterable<ast.Field> {
  List<bool> get isIncludedValues => map((c) => c.isIncluded).toList();
}

extension on Iterable<ast.Method> {
  List<String> get finalNames => map((m) => m.finalName).toList();
}

extension on Iterable<ast.Param> {
  List<String> get finalNames => map((p) => p.finalName).toList();
}

extension on Iterable<ast.Field> {
  List<String> get finalNames => map((f) => f.finalName).toList();
}

Future<void> rename(ast.Classes classes) async {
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
  classes.accept(Renamer(config));
}

base class CustomVisitor extends Visitor {
  CustomVisitor() : super.base();

  @override
  void visitClass(ClassDecl c) {
    if (c.binaryName.contains('y')) {
      c.isIncluded = false;
    }
  }

  @override
  void visitMethod(Method method) {
    if (method.name == 'Bar') {
      method.isIncluded = false;
    }
  }

  @override
  void visitField(Field field) {
    if (field.name == 'Bar') {
      field.isIncluded = false;
    }
  }
}

void main() {
  test('Exclude something using custom Visitor subclass', () async {
    final classes = ast.Classes({
      'Foo': ast.ClassDecl(
        binaryName: 'Foo',
        declKind: ast.DeclKind.classKind,
        superclass: ast.DeclaredType.object,
        methods: [
          ast.Method(name: 'foo', returnType: ast.DeclaredType.object),
          ast.Method(name: 'Bar', returnType: ast.DeclaredType.object),
          ast.Method(name: 'foo1', returnType: ast.DeclaredType.object),
          ast.Method(name: 'Bar', returnType: ast.DeclaredType.object),
        ],
        fields: [
          ast.Field(name: 'foo', type: ast.DeclaredType.object),
          ast.Field(name: 'Bar', type: ast.DeclaredType.object),
          ast.Field(name: 'foo1', type: ast.DeclaredType.object),
          ast.Field(name: 'Bar', type: ast.DeclaredType.object),
        ],
      ),
      'y.Foo': ast.ClassDecl(
          binaryName: 'y.Foo',
          declKind: ast.DeclKind.classKind,
          superclass: ast.DeclaredType.object,
          methods: [
            ast.Method(name: 'foo', returnType: ast.DeclaredType.object),
            ast.Method(name: 'Bar', returnType: ast.DeclaredType.object),
          ],
          fields: [
            ast.Field(name: 'foo', type: ast.DeclaredType.object),
            ast.Field(name: 'Bar', type: ast.DeclaredType.object),
          ]),
    });

    final simpleClasses = Classes(classes);
    simpleClasses.accept(CustomVisitor());

    expect(classes.decls['y.Foo']?.isIncluded, false);
    expect(classes.decls['Foo']?.isIncluded, true);

    expect(classes.decls['Foo']?.fields.isIncludedValues,
        [true, false, true, false]);
    expect(classes.decls['Foo']?.methods.isIncludedValues,
        [true, false, true, false]);
  });
  test('Exclude something using the user excluder, Simple AST', () async {
    final classes = ast.Classes({
      'Foo': ast.ClassDecl(
        binaryName: 'Foo',
        declKind: ast.DeclKind.classKind,
        superclass: ast.DeclaredType.object,
        methods: [
          ast.Method(name: 'foo', returnType: ast.DeclaredType.object),
          ast.Method(name: 'Bar', returnType: ast.DeclaredType.object),
          ast.Method(name: 'foo1', returnType: ast.DeclaredType.object),
          ast.Method(name: 'Bar', returnType: ast.DeclaredType.object),
        ],
        fields: [
          ast.Field(name: 'foo', type: ast.DeclaredType.object),
          ast.Field(name: 'Bar', type: ast.DeclaredType.object),
          ast.Field(name: 'foo1', type: ast.DeclaredType.object),
          ast.Field(name: 'Bar', type: ast.DeclaredType.object),
        ],
      ),
      'y.Foo': ast.ClassDecl(
          binaryName: 'y.Foo',
          declKind: ast.DeclKind.classKind,
          superclass: ast.DeclaredType.object,
          methods: [
            ast.Method(name: 'foo', returnType: ast.DeclaredType.object),
            ast.Method(name: 'Bar', returnType: ast.DeclaredType.object),
          ],
          fields: [
            ast.Field(name: 'foo', type: ast.DeclaredType.object),
            ast.Field(name: 'Bar', type: ast.DeclaredType.object),
          ]),
    });

    final simpleClasses = Classes(classes);
    simpleClasses.accept(
      Visitor(
        classDecl: (c) {
          if (c.binaryName.contains('y')) {
            c.isIncluded = false;
          }
        },
        method: (method) {
          if (method.name == 'Bar') {
            method.isIncluded = false;
          }
        },
        field: (field) {
          if (field.name == 'Bar') {
            field.isIncluded = false;
          }
        },
      ),
    );

    expect(classes.decls['y.Foo']?.isIncluded, false);
    expect(classes.decls['Foo']?.isIncluded, true);

    expect(classes.decls['Foo']?.fields.isIncludedValues,
        [true, false, true, false]);
    expect(classes.decls['Foo']?.methods.isIncludedValues,
        [true, false, true, false]);
  });

  test('Rename classes, fields, methods and params using the user renamer',
      () async {
    final classes = ast.Classes({
      'Foo': ast.ClassDecl(
        binaryName: 'Foo',
        declKind: ast.DeclKind.classKind,
        superclass: ast.DeclaredType.object,
        methods: [
          ast.Method(name: 'Foo', returnType: ast.DeclaredType.object),
          ast.Method(name: 'Foo', returnType: ast.DeclaredType.object),
          ast.Method(name: 'Foo1', returnType: ast.DeclaredType.object),
          ast.Method(name: 'Foo1', returnType: ast.DeclaredType.object),
        ],
        fields: [
          ast.Field(name: 'Foo', type: ast.DeclaredType.object),
          ast.Field(name: 'Foo', type: ast.DeclaredType.object),
          ast.Field(name: 'Foo1', type: ast.DeclaredType.object),
          ast.Field(name: 'Foo1', type: ast.DeclaredType.object),
        ],
      ),
      'y.Foo': ast.ClassDecl(
        binaryName: 'y.Foo',
        declKind: ast.DeclKind.classKind,
        superclass: ast.DeclaredType.object,
        methods: [
          ast.Method(name: 'Foo', returnType: ast.DeclaredType.object, params: [
            ast.Param(name: 'Foo', type: ast.DeclaredType.object),
            ast.Param(name: 'Foo1', type: ast.DeclaredType.object),
          ]),
          ast.Method(name: '<init>', returnType: ast.DeclaredType.object)
        ],
      ),
    });

    final simpleClasses = Classes(classes);
    simpleClasses.accept(
      Visitor(
        classDecl: (c) {
          if (c.originalName.contains('Foo')) {
            c.name = c.originalName.replaceAll('Foo', 'Bar');
          }
        },
        method: (method) {
          if (method.originalName.contains('Foo')) {
            method.name = method.originalName.replaceAll('Foo', 'Bar');
          }
          if (method.isConstructor) {
            method.name = 'constructor';
          }
        },
        field: (field) {
          if (field.originalName.contains('Foo')) {
            field.name = field.originalName.replaceAll('Foo', 'Bar');
          }
        },
        param: (parameter) {
          if (parameter.originalName.contains('Foo')) {
            parameter.name = parameter.originalName.replaceAll('Foo', 'Bar');
          }
        },
      ),
    );

    await rename(classes);

    expect(classes.decls['Foo']?.finalName, 'Bar');
    expect(classes.decls['y.Foo']?.finalName, r'Bar$1');

    expect(classes.decls['Foo']?.fields.finalNames,
        ['Bar', r'Bar$1', 'Bar1', r'Bar1$1']);

    expect(classes.decls['Foo']?.methods.finalNames,
        [r'Bar$2', r'Bar$3', r'Bar1$2', r'Bar1$3']);

    expect(classes.decls['y.Foo']?.methods.finalNames, [r'Bar', 'constructor']);

    expect(classes.decls['y.Foo']?.methods.first.params.finalNames,
        ['Bar', 'Bar1']);
  });

  test('Rename interface mixin using the user visitor', () async {
    final classes = ast.Classes({
      'Foo': ast.ClassDecl(
        binaryName: 'Foo',
        declKind: ast.DeclKind.interfaceKind,
        superclass: ast.DeclaredType.object,
      ),
    });

    Classes(classes).accept(
      Visitor(
        classDecl: (c) {
          if (c.originalName == 'Foo') {
            c.interfaceMixinName = 'FooInterface';
          }
        },
      ),
    );

    expect(
      classes.decls['Foo']!.userDefinedInterfaceMixinName,
      'FooInterface',
    );

    await rename(classes);

    expect(
      classes.decls['Foo']!.finalInterfaceMixinName,
      'FooInterface',
    );
  });

  test('Use the renamed interface mixin in generated bindings', () async {
    final tempDirectory = Directory.systemTemp.createTempSync(
      'jnigen_interface_mixin_test_',
    );
    addTearDown(() => tempDirectory.deleteSync(recursive: true));

    final output = tempDirectory.uri.resolve('bindings.dart');
    final config = JniGenerator(
      input: Input(classes: []),
      output: Output(
        dart: DartOutput(
          path: output,
          structure: OutputStructure.singleFile,
        ),
      ),
    );

    final classes = ast.Classes({
      'Foo': ast.ClassDecl(
        binaryName: 'Foo',
        declKind: ast.DeclKind.interfaceKind,
        superclass: ast.DeclaredType.object,
        methods: [
          ast.Method(
            name: 'run',
            returnType: ast.PrimitiveType.fromJson({'name': 'void'}),
          ),
        ],
      ),
    });

    Classes(classes).accept(
      Visitor(
        classDecl: (c) {
          if (c.originalName == 'Foo') {
            c.interfaceMixinName = 'FooInterface';
          }
        },
      ),
    );

    await classes.accept(Linker(config));
    classes.accept(Renamer(config));
    await classes.accept(DartGenerator(config));

    final content = File.fromUri(output).readAsStringSync();

    expect(
      content,
      contains('abstract base mixin class FooInterface'),
    );
    expect(
      content,
      contains('final class _FooInterface with FooInterface'),
    );
    expect(
      content,
      contains(r'FooInterface $impl'),
    );
    expect(
      content,
      isNot(contains(r'abstract base mixin class $Foo')),
    );
  });

  test('Disable interface implementations using the user visitor', () async {
    final tempDirectory = getTempDir('jnigen_disable_interface_impl_test_');
    addTearDown(() => tempDirectory.deleteSync(recursive: true));

    final output = tempDirectory.uri.resolve('bindings.dart');
    final config = JniGenerator(
      input: Input(classes: []),
      output: Output(
        dart: DartOutput(
          path: output,
          structure: OutputStructure.singleFile,
        ),
      ),
    );

    final void_ = ast.PrimitiveType.fromJson({'name': 'void'});
    final classes = ast.Classes({
      'Foo': ast.ClassDecl(
        binaryName: 'Foo',
        declKind: ast.DeclKind.interfaceKind,
        superclass: ast.DeclaredType.object,
        methods: [
          ast.Method(name: 'run', returnType: void_),
        ],
      ),
      'Bar': ast.ClassDecl(
        binaryName: 'Bar',
        declKind: ast.DeclKind.interfaceKind,
        superclass: ast.DeclaredType.object,
        methods: [
          ast.Method(name: 'run', returnType: void_),
        ],
      ),
      'Baz': ast.ClassDecl(
        binaryName: 'Baz',
        declKind: ast.DeclKind.classKind,
        superclass: ast.DeclaredType.object,
        methods: [
          ast.Method(name: 'run', returnType: void_),
        ],
      ),
    });

    final defaultValues = <String, bool>{};
    Classes(classes).accept(
      Visitor(
        classDecl: (c) {
          defaultValues[c.originalName] = c.generateInterfaceImplementations;
          if (c.originalName == 'Foo') {
            c.generateInterfaceImplementations = false;
          } else if (c.originalName == 'Bar') {
            c.interfaceMixinName = 'BarInterface';
            c.generateInterfaceImplementations = false;
          } else if (c.originalName == 'Baz') {
            c.generateInterfaceImplementations = false;
          }
        },
      ),
    );

    expect(defaultValues, {'Foo': true, 'Bar': true, 'Baz': true});
    expect(classes.decls['Foo']!.generateInterfaceImplementations, isFalse);
    expect(classes.decls['Bar']!.generateInterfaceImplementations, isFalse);
    expect(classes.decls['Baz']!.generateInterfaceImplementations, isFalse);

    await classes.accept(Linker(config));
    classes.accept(Renamer(config));
    await classes.accept(DartGenerator(config));

    final analyzeResult =
        Process.runSync(dartExecutable, ['analyze', output.toFilePath()]);
    expect(analyzeResult.exitCode, 0, reason: analyzeResult.stdout as String);

    final content = File.fromUri(output).readAsStringSync();

    // Extension types, methods, and $Type$ classes are still generated.
    expect(content, contains('extension type Foo._('));
    expect(content, contains('extension type Bar._('));
    expect(content, contains('extension type Baz._('));
    expect(content, contains(r'final class $Foo$Type$'));
    expect(content, contains(r'final class $Bar$Type$'));
    expect(content, contains(r'final class $Baz$Type$'));
    expect(content, contains('void run()'));

    // Interface implementation boilerplate is omitted for Foo and Bar.
    expect(content, isNot(contains(r'_$impls')));
    expect(content, isNot(contains(r'_$invoke')));
    expect(content, isNot(contains('implementIn')));
    expect(content, isNot(contains('.implement(')));
    expect(content, isNot(contains(r'abstract base mixin class $Foo')));
    expect(content, isNot(contains(r'final class _$Foo')));
    expect(content, isNot(contains('abstract base mixin class BarInterface')));
    expect(content, isNot(contains('final class _BarInterface')));
  });
}
