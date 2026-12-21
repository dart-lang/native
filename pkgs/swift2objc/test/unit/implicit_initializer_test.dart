// Copyright (c) 2024, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';

import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:swift2objc/src/ast/ast.dart';
import 'package:swift2objc/src/config.dart';
import 'package:swift2objc/src/context.dart';
import 'package:swift2objc/src/transformer/transformer.dart';
import 'package:swift2objc/swift2objc.dart';
import 'package:test/test.dart';

import '../utils.dart';

void main() {
  final context = Context(Logger.root);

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
          transform(context, [struct], filter: (_) => true).single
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
          transform(context, [struct], filter: (_) => true).single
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
          transform(context, [struct], filter: (_) => true).single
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
          transform(context, [struct], filter: (_) => true).single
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
          transform(context, [struct], filter: (_) => true).single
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

      final result = transform(context, [struct], filter: (_) => true);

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
          transform(context, [outerStruct], filter: (_) => true).single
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
            transform(context, [struct], filter: (_) => true).single
                as ClassDeclaration;

        expect(result.initializers, isEmpty);
      },
    );

    StructDeclaration pointStruct(InputConfig source) => StructDeclaration(
      id: 'PointStruct',
      name: 'Point',
      source: source,
      availability: [],
      properties: [
        PropertyDeclaration(
          id: 'PointStruct::x',
          name: 'x',
          source: source,
          availability: [],
          type: intType,
          hasSetter: true,
          isStatic: false,
        ),
      ],
    );

    test('skips structs from external ModuleInputConfig', () {
      final struct = pointStruct(
        const ModuleInputConfig(module: 'ExternalModule'),
      );

      final result =
          transform(context, [struct], filter: (_) => true).single
              as ClassDeclaration;

      expect(result.initializers, isEmpty);
    });

    test('skips structs from external JsonFileInputConfig', () {
      final struct = pointStruct(
        JsonFileInputConfig(jsonFile: Uri.file('external.symbols.json')),
      );

      final result =
          transform(context, [struct], filter: (_) => true).single
              as ClassDeclaration;

      expect(result.initializers, isEmpty);
    });

    test('skips nested structs from external module', () {
      const externalSource = ModuleInputConfig(module: 'ExternalModule');
      final nestedStruct = StructDeclaration(
        id: 'ExternalOuter::Inner',
        name: 'Inner',
        source: externalSource,
        availability: [],
        properties: [
          PropertyDeclaration(
            id: 'ExternalOuter::Inner::value',
            name: 'value',
            source: externalSource,
            availability: [],
            type: intType,
            hasSetter: true,
            isStatic: false,
          ),
        ],
      );
      final outerStruct = StructDeclaration(
        id: 'ExternalOuter',
        name: 'ExternalOuter',
        source: externalSource,
        availability: [],
        properties: [
          PropertyDeclaration(
            id: 'ExternalOuter::id',
            name: 'id',
            source: externalSource,
            availability: [],
            type: intType,
            hasSetter: true,
            isStatic: false,
          ),
        ],
        nestedDeclarations: [nestedStruct],
      );
      nestedStruct.nestingParent = outerStruct;

      final outerResult =
          transform(context, [outerStruct], filter: (_) => true).single
              as ClassDeclaration;

      expect(outerResult.initializers, isEmpty);
      final innerResult =
          outerResult.nestedDeclarations.single as ClassDeclaration;
      expect(innerResult.initializers, isEmpty);
    });

    test('synthesizes implicit init for struct from FilesInputConfig', () {
      final struct = pointStruct(
        FilesInputConfig(files: [Uri.file('local.swift')]),
      );

      final result =
          transform(context, [struct], filter: (_) => true).single
              as ClassDeclaration;

      expect(result.initializers.length, equals(1));
      expect(result.initializers.first.id, equals('PointStruct-implicit_init'));
      expect(result.initializers.first.params.map((p) => p.name), ['x']);
    });
  });

  group('External Module Implicit Initializer', testOn: 'mac-os', () {
    test('wrapper for external module struct compiles without synthesizing '
        'inaccessible memberwise init', () async {
      final tempDir = Directory.systemTemp.createTempSync(
        'swift2objc_external_struct_init_',
      );
      addTearDown(() {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      });

      final externalSwiftFile = p.join(tempDir.path, 'external.swift');
      File(externalSwiftFile).writeAsStringSync('''
public struct ExternalPoint {
  public var x: Int
  public var y: Int
}

public struct ExternalWithExplicitInit {
  public var x: Int
  public init(x: Int) {
    self.x = x
  }
}
''');

      final compileResult = await Process.run('swiftc', [
        externalSwiftFile,
        '-emit-module',
        '-emit-module-path',
        p.join(tempDir.path, 'ExternalMod.swiftmodule'),
        '-emit-symbol-graph',
        '-emit-symbol-graph-dir',
        tempDir.path,
        '-module-name',
        'ExternalMod',
      ], workingDirectory: tempDir.path);
      expect(
        compileResult.exitCode,
        0,
        reason: '${compileResult.stdout}\n${compileResult.stderr}',
      );

      final symbolGraphPath = p.join(tempDir.path, 'ExternalMod.symbols.json');
      final outputFile = p.join(tempDir.path, 'wrapper.swift');
      final workDir = Directory(p.join(tempDir.path, 'work'));

      await Swift2ObjCGenerator(
        inputs: [JsonFileInputConfig(jsonFile: Uri.file(symbolGraphPath))],
        outputFile: Uri.file(outputFile),
        tempDir: workDir.uri,
      ).generate(logger: Logger.root);

      await expectValidSwift([outputFile], extraArgs: ['-I', tempDir.path]);

      final generated = File(outputFile).readAsStringSync();
      expect(generated, contains('class ExternalPointWrapper'));
      expect(generated, isNot(contains('ExternalPoint(x:')));
      expect(generated, contains('class ExternalWithExplicitInitWrapper'));
      expect(generated, contains('ExternalWithExplicitInit(x:'));
    });
  });
}
