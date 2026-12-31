// Copyright (c) 2024, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';

import 'package:jnigen/jnigen.dart';
import 'package:jnigen/src/bindings/dart_generator.dart';
import 'package:jnigen/src/bindings/linker.dart';
import 'package:jnigen/src/bindings/renamer.dart';
import 'package:jnigen/src/elements/elements.dart' as ast;
import 'package:test/test.dart';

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

  test('Edit documentation using the user visitor', () async {
    final classes = ast.Classes({
      'Foo': ast.ClassDecl(
        binaryName: 'Foo',
        declKind: ast.DeclKind.classKind,
        superclass: ast.DeclaredType.object,
        javadoc: ast.JavaDocComment(comment: 'Original class docs.'),
        methods: [
          ast.Method(
            name: 'run',
            returnType: ast.PrimitiveType.fromJson({'name': 'void'}),
            javadoc: ast.JavaDocComment(
              comment: 'Original method.\n@deprecated Use other.',
            ),
            annotations: [
              const ast.Annotation(binaryName: 'java.lang.Deprecated'),
            ],
          ),
          ast.Method(
            name: 'extra',
            returnType: ast.PrimitiveType.fromJson({'name': 'void'}),
            params: [
              ast.Param(
                name: 'n',
                type: ast.PrimitiveType.fromJson({'name': 'int'}),
                javadoc: ast.JavaDocComment(comment: 'count'),
              ),
            ],
          ),
        ],
        fields: [
          ast.Field(
            name: 'value',
            type: ast.DeclaredType.object,
            javadoc: ast.JavaDocComment(comment: 'Original field.'),
          ),
        ],
      ),
    });

    Classes(classes).accept(
      Visitor(
        classDecl: (c) {
          expect(c.documentation, 'Original class docs.');
          c.documentation = 'Replacement class docs.';
        },
        method: (method) {
          if (method.originalName == 'run') {
            expect(
              method.documentation,
              'Original method.\n@deprecated Use other.',
            );
            method.documentation = 'Custom method without the tag.';
          }
          if (method.originalName == 'extra') {
            expect(method.documentation, '');
            method.documentation = 'Inserted method docs.';
          }
        },
        field: (field) {
          expect(field.documentation, 'Original field.');
          field.documentation = '';
        },
        param: (parameter) {
          expect(parameter.documentation, 'count');
          parameter.documentation = 'times';
        },
      ),
    );

    expect(
      classes.decls['Foo']!.javadoc?.userDefinedComment,
      'Replacement class docs.',
    );
    expect(classes.decls['Foo']!.fields.single.javadoc?.userDefinedComment, '');
    expect(
      classes.decls['Foo']!.methods.first.javadoc?.userDefinedComment,
      'Custom method without the tag.',
    );
    expect(
      classes
          .decls['Foo']!.methods[1].params.single.javadoc?.userDefinedComment,
      'times',
    );

    final tempDirectory = Directory.systemTemp.createTempSync(
      'jnigen_docs_visitor_test_',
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

    await classes.accept(Linker(config));
    classes.accept(Renamer(config));
    await classes.accept(DartGenerator(config));

    final content = File.fromUri(output).readAsStringSync();
    expect(content, contains('Replacement class docs.'));
    expect(content, isNot(contains('Original class docs.')));
    expect(content, contains('Custom method without the tag.'));
    expect(content, isNot(contains('Original method.')));
    expect(content, contains('Inserted method docs.'));
    expect(content, isNot(contains('Original field.')));
    expect(content, contains("Deprecated('Use other.')"));
  });

  test('Clearing documentation also omits the link to the Java documentation',
      () async {
    final classes = ast.Classes({
      'Foo': ast.ClassDecl(
        binaryName: 'Foo',
        declKind: ast.DeclKind.classKind,
        superclass: ast.DeclaredType.object,
        methods: [
          for (final name in ['kept', 'cleared'])
            ast.Method(
              name: name,
              returnType: ast.PrimitiveType.fromJson({'name': 'void'}),
            ),
        ],
      ),
    });

    Classes(classes).accept(
      Visitor(
        method: (method) {
          if (method.originalName == 'cleared') method.documentation = '';
        },
      ),
    );

    final tempDirectory = Directory.systemTemp.createTempSync(
      'jnigen_docs_link_test_',
    );
    addTearDown(() => tempDirectory.deleteSync(recursive: true));

    final output = tempDirectory.uri.resolve('bindings.dart');
    final config = JniGenerator(
      input: Input(
        classes: [],
        mavenDownloads: MavenDownloads(sourceDeps: ['com.example:foo:1.0.0']),
      ),
      output: Output(
        dart: DartOutput(
          path: output,
          structure: OutputStructure.singleFile,
        ),
      ),
    );

    await classes.accept(Linker(config));
    classes.accept(Renamer(config));
    await classes.accept(DartGenerator(config));

    final content = File.fromUri(output).readAsStringSync();
    expect(content, contains('Foo.html#kept())'));
    expect(content, isNot(contains('Foo.html#cleared())')));
  });
}
