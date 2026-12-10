// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:swift2objc/src/ast/_core/interfaces/declaration.dart';
import 'package:swift2objc/src/ast/_core/shared/parameter.dart';
import 'package:swift2objc/src/ast/declarations/built_in/built_in_declaration.dart';
import 'package:swift2objc/src/ast/declarations/compounds/class_declaration.dart';
import 'package:swift2objc/src/ast/declarations/compounds/enum_declaration.dart';
import 'package:swift2objc/src/ast/declarations/compounds/extension_declaration.dart';
import 'package:swift2objc/src/ast/declarations/compounds/members/initializer_declaration.dart';
import 'package:swift2objc/src/ast/declarations/compounds/members/method_declaration.dart';
import 'package:swift2objc/src/ast/declarations/compounds/members/property_declaration.dart';
import 'package:swift2objc/src/ast/declarations/compounds/struct_declaration.dart';
import 'package:swift2objc/src/ast/declarations/globals/globals.dart';
import 'package:swift2objc/src/public_ast/public_ast_builder.dart';
import 'package:swift2objc/swift2objc.dart';
import 'package:test/test.dart';

final class _RecordingVisitor extends Visitor {
  final List<String> log = [];

  _RecordingVisitor() : super.base();

  @override
  void visitSwiftClass(SwiftClass node) =>
      log.add('SwiftClass:${node.originalName}');

  @override
  void visitStruct(Struct node) => log.add('Struct:${node.originalName}');

  @override
  void visitEnum(EnumClass node) => log.add('EnumClass:${node.originalName}');

  @override
  void visitExtension(Extension node) =>
      log.add('Extension:${node.extendedType.originalName}');

  @override
  void visitFunc(Func node) => log.add('Func:${node.originalName}');

  @override
  void visitGlobal(Global node) => log.add('Global:${node.originalName}');

  @override
  void visitMethod(Method node) => log.add('Method:${node.originalName}');

  @override
  void visitProperty(Property node) => log.add('Property:${node.originalName}');

  @override
  void visitInitializer(Initializer node) =>
      log.add('Initializer:${node.fullName}');

  @override
  void visitEnumCase(EnumCase node) => log.add('EnumCase:${node.originalName}');

  @override
  void visitParam(Param node) => log.add('Param:${node.originalName}');
}

void main() {
  group('Public AST, Visitor & ApiDumperVisitor', () {
    test(
      'defaults, parent links, shared Extension.extendedType, and traversal',
      () {
        final innerClass = ClassDeclaration(
          id: 's:Inner',
          name: 'Inner',
          source: null,
          availability: const [],
        );
        final prop = PropertyDeclaration(
          id: 's:Outer:prop',
          name: 'prop',
          source: null,
          availability: const [],
          type: intType,
          hasSetter: true,
        );
        final initDecl = InitializerDeclaration(
          id: 's:Outer:init',
          source: null,
          availability: const [],
          params: [Parameter(name: 'x', type: intType)],
          hasObjCAnnotation: false,
          isOverriding: false,
          throws: false,
          async: false,
          isFailable: false,
        );
        final asyncInitDecl = InitializerDeclaration(
          id: 's:Outer:asyncInit',
          source: null,
          availability: const [],
          params: [],
          hasObjCAnnotation: false,
          isOverriding: false,
          throws: false,
          async: true,
          isFailable: false,
        );
        final method = MethodDeclaration(
          id: 's:Outer:greet',
          name: 'greet',
          source: null,
          availability: const [],
          returnType: voidType,
          params: [Parameter(name: 'to', type: stringType)],
        );
        final outerClass = ClassDeclaration(
          id: 's:Outer',
          name: 'Outer',
          source: null,
          availability: const [],
          properties: [prop],
          initializers: [initDecl, asyncInitDecl],
          methods: [method],
          nestedDeclarations: [innerClass],
        );
        innerClass.nestingParent = outerClass;

        final extMethod = MethodDeclaration(
          id: 's:Outer:extFn',
          name: 'extFn',
          source: null,
          availability: const [],
          returnType: voidType,
          params: [],
          isExtensionMember: true,
        );
        final extDecl = ExtensionDeclaration(
          id: 's:Outer-extension',
          name: 'Outer',
          source: null,
          availability: const [],
          extendedType: outerClass.asDeclaredType,
          methods: [extMethod],
        );

        final enumCase = EnumCaseDeclaration(
          id: 's:MyEnum:val',
          name: 'val',
          source: null,
          availability: const [],
          params: [EnumCaseParam(name: 'code', type: intType)],
        );
        final enumDecl = EnumDeclaration(
          id: 's:MyEnum',
          name: 'MyEnum',
          source: null,
          availability: const [],
          cases: [enumCase],
          properties: [],
          methods: [],
          initializers: [],
        );

        final structDecl = StructDeclaration(
          id: 's:Point',
          name: 'Point',
          source: null,
          availability: const [],
        );

        final funcDecl = GlobalFunctionDeclaration(
          id: 's:doWork',
          name: 'doWork',
          source: null,
          availability: const [],
          params: [Parameter(name: 'n', type: intType)],
          returnType: voidType,
        );
        final globalDecl = GlobalVariableDeclaration(
          id: 's:version',
          name: 'version',
          source: null,
          availability: const [],
          type: intType,
          isConstant: true,
          throws: false,
          async: false,
        );

        final roots = buildPublicAst([
          ...builtInDeclarations, // Must be filtered out.
          outerClass,
          extDecl,
          enumDecl,
          structDecl,
          funcDecl,
          globalDecl,
        ]);

        expect(roots, hasLength(6));

        final outer = roots.whereType<SwiftClass>().single;
        final inner = outer.nestedDeclarations.single as SwiftClass;
        final ext = roots.whereType<Extension>().single;
        final myEnum = roots.whereType<EnumClass>().single;
        final point = roots.whereType<Struct>().single;
        final func = roots.whereType<Func>().single;
        final global = roots.whereType<Global>().single;

        // Default inclusion flags
        expect(outer.isIncluded, isFalse);
        expect(outer.includeExtensions, isTrue);
        expect(inner.isIncluded, isFalse);
        expect(ext.isIncluded, isFalse);
        expect(myEnum.isIncluded, isFalse);
        expect(point.isIncluded, isFalse);
        expect(func.isIncluded, isFalse);
        expect(global.isIncluded, isFalse);

        expect(outer.properties.single.isIncluded, isTrue);
        expect(outer.initializers.first.isIncluded, isTrue);
        expect(outer.methods.single.isIncluded, isTrue);
        expect(ext.methods.single.isIncluded, isTrue);
        expect(myEnum.cases.single.isIncluded, isTrue);

        // Default wrapper names
        expect(outer.originalName, 'Outer');
        expect(outer.name, 'OuterWrapper');
        expect(point.name, 'PointWrapper');
        expect(myEnum.name, 'MyEnumWrapper');
        expect(func.name, 'doWorkWrapper');
        expect(global.name, 'versionWrapper');
        expect(outer.initializers[0].name, 'init');
        expect(outer.initializers[1].name, 'initWrapper');
        expect(outer.methods.single.name, 'greet');
        expect(outer.properties.single.name, 'prop');
        expect(myEnum.cases.single.name, 'val');
        expect(myEnum.cases.single.params.single.name, 'code');

        // Parent links and identical Extension.extendedType reference
        expect(outer.parent, isNull);
        expect(inner.parent, same(outer));
        expect(ext.extendedType, same(outer));
        expect(outer.properties.single.parent, same(outer));
        expect(outer.methods.single.parent, same(outer));
        expect(
          outer.methods.single.params.single.parent,
          same(outer.methods.single),
        );
        expect(ext.methods.single.parent, same(ext));
        expect(myEnum.cases.single.parent, same(myEnum));
        expect(
          myEnum.cases.single.params.single.parent,
          same(myEnum.cases.single),
        );

        // Mutations propagate to backing internal AST
        outer.isIncluded = true;
        outer.includeExtensions = false;
        outer.name = 'CustomOuter';
        outer.methods.single.isIncluded = false;
        expect(outerClass.isIncluded, isTrue);
        expect(outerClass.includeExtensions, isFalse);
        expect(outerClass.wrapperName, 'CustomOuter');
        expect(method.isIncluded, isFalse);

        // Subclass Visitor traversal order
        final recorder = _RecordingVisitor();
        recorder.visitAll([outer, ext, myEnum]);
        expect(recorder.log, [
          'SwiftClass:Outer',
          'Property:prop',
          'Initializer:init:x',
          'Param:x',
          'Initializer:init',
          'Method:greet',
          'Param:to',
          'SwiftClass:Inner',
          'Extension:Outer',
          'Method:extFn',
          'EnumClass:MyEnum',
          'EnumCase:val',
          'Param:code',
        ]);

        // ApiDumperVisitor formatting
        final dumped = ApiDumperVisitor.dump([
          outer,
          ext,
          myEnum,
          func,
          global,
        ]);
        expect(
          dumped,
          equals(
            'SwiftClass(Outer, s:Outer)\n'
            'Property(prop, SwiftClass(Outer, s:Outer))\n'
            'Initializer(init:x, SwiftClass(Outer, s:Outer))\n'
            'Param(x, Initializer(init:x, SwiftClass(Outer, s:Outer)))\n'
            'Initializer(init, SwiftClass(Outer, s:Outer))\n'
            'Method(greet:to, SwiftClass(Outer, s:Outer))\n'
            'Param(to, Method(greet:to, SwiftClass(Outer, s:Outer)))\n'
            'SwiftClass(Inner, s:Inner, parent: SwiftClass(Outer, s:Outer))\n'
            'Extension(Outer, s:Outer-extension, SwiftClass(Outer, s:Outer))\n'
            'Method(extFn, Extension(Outer, s:Outer-extension, '
            'SwiftClass(Outer, s:Outer)))\n'
            'EnumClass(MyEnum, s:MyEnum)\n'
            'EnumCase(val, EnumClass(MyEnum, s:MyEnum))\n'
            'Param(code, EnumCase(val, EnumClass(MyEnum, s:MyEnum)))\n'
            'Func(doWork, s:doWork)\n'
            'Param(n, Func(doWork, s:doWork))\n'
            'Global(version, s:version)\n',
          ),
        );
      },
    );

    test(
      'skips built-in extension targets and preserves parent for flat nested '
      'declarations',
      () {
        final builtInExtMethod = MethodDeclaration(
          id: 's:NSObject:extFn',
          name: 'extFn',
          source: null,
          availability: const [],
          returnType: voidType,
          params: [],
          isExtensionMember: true,
        );
        final builtInExt = ExtensionDeclaration(
          id: 's:NSObject-extension',
          name: 'NSObject',
          source: null,
          availability: const [],
          extendedType: objectType,
          methods: [builtInExtMethod],
        );

        final innerClass = ClassDeclaration(
          id: 's:0_Inner',
          name: 'Inner',
          source: null,
          availability: const [],
        );
        final outerClass = ClassDeclaration(
          id: 's:1_Outer',
          name: 'Outer',
          source: null,
          availability: const [],
          nestedDeclarations: [innerClass],
        );
        innerClass.nestingParent = outerClass;

        // Pass innerClass before outerClass (and with a lexicographically
        // earlier ID) to verify nested compounds are never cached with a null
        // parent or duplicated as top-level roots.
        final roots = buildPublicAst([builtInExt, innerClass, outerClass]);

        expect(roots, hasLength(1));
        final outer = roots.single as SwiftClass;
        expect(outer.originalName, 'Outer');
        expect(outer.parent, isNull);
        expect(outer.nestedDeclarations, hasLength(1));
        final inner = outer.nestedDeclarations.single;
        expect(inner.originalName, 'Inner');
        expect(inner.parent, same(outer));
      },
    );

    test(
      'Swift2ObjCGenerator.dumpApi() dumps parsed Swift API including implicit '
      'struct initializer',
      () async {
        final tempDir = Directory.systemTemp.createTempSync(
          'swift2objc_dump_api_',
        );
        try {
          final inputFile = File(p.join(tempDir.path, 'input.swift'))
            ..writeAsStringSync('''
import Foundation

public struct Point {
  public var x: Int
  public var y: Int
}

public class Greeter {
  public func hello(name: String) -> String { name }
}

public func topLevelFunc(count: Int) -> Int { count }
''');
          final dump = await Swift2ObjCGenerator(
            inputs: [
              FilesInputConfig(files: [inputFile.uri]),
            ],
            outputFile: File(p.join(tempDir.path, 'unused.swift')).uri,
          ).dumpApi();

          expect(dump, contains('Struct(Point,'));
          expect(dump, contains('Property(x, Struct(Point,'));
          expect(dump, contains('Property(y, Struct(Point,'));
          expect(dump, contains('Initializer(init:x:y, Struct(Point,'));
          expect(dump, contains('SwiftClass(Greeter,'));
          expect(dump, contains('Method(hello:name, SwiftClass(Greeter,'));
          expect(dump, contains('Func(topLevelFunc,'));
        } finally {
          tempDir.deleteSync(recursive: true);
        }
      },
      onPlatform: {'!mac-os': const Skip('Requires macOS Swift toolchain')},
      timeout: const Timeout(Duration(minutes: 5)),
    );
  });
}
