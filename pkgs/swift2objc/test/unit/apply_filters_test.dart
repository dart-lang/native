// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'package:logging/logging.dart';
import 'package:swift2objc/src/ast/ast.dart';
import 'package:swift2objc/src/config.dart';
import 'package:swift2objc/src/context.dart';
import 'package:swift2objc/src/transformer/apply_filters.dart';
import 'package:swift2objc/src/transformer/synthesize_implicit_struct_initializers.dart';
import 'package:swift2objc/src/transformer/transformer.dart';
import 'package:swift2objc/swift2objc.dart' as public_ast;
import 'package:test/test.dart';

import 'ast_test_utils.dart';

void main() {
  final context = Context(Logger.root);

  group('default AST inclusion flags', () {
    test(
      'top-level declarations default to excluded and includeExtensions',
      () {
        final cls = ClassDeclaration(
          id: 'c:A',
          name: 'A',
          source: null,
          availability: const [],
        );
        final st = StructDeclaration(
          id: 's:B',
          name: 'B',
          source: null,
          availability: const [],
        );
        final en = EnumDeclaration(
          id: 'e:C',
          name: 'C',
          source: null,
          availability: const [],
          cases: const [],
          hasCases: false,
          properties: const [],
          methods: const [],
          initializers: const [],
        );
        final proto = ProtocolDeclaration(
          id: 'p:D',
          name: 'D',
          source: null,
          availability: const [],
          properties: const [],
          methods: const [],
          initializers: const [],
          conformedProtocols: const [],
          typeParams: const [],
        );
        final ext = ExtensionDeclaration(
          id: 'ext:A',
          name: 'A',
          source: null,
          availability: const [],
          extendedType: cls.asDeclaredType,
        );
        final gFunc = GlobalFunctionDeclaration(
          id: 'gf:f',
          name: 'f',
          source: null,
          availability: const [],
          params: const [],
          returnType: intType,
        );
        final gVar = GlobalVariableDeclaration(
          id: 'gv:v',
          name: 'v',
          source: null,
          availability: const [],
          type: intType,
          isConstant: true,
          throws: false,
          async: false,
        );

        expect(cls.isIncluded, isFalse);
        expect(cls.includeExtensions, isTrue);
        expect(st.isIncluded, isFalse);
        expect(st.includeExtensions, isTrue);
        expect(en.isIncluded, isFalse);
        expect(en.includeExtensions, isTrue);
        expect(proto.isIncluded, isFalse);
        expect(proto.includeExtensions, isTrue);
        expect(ext.isIncluded, isFalse);
        expect(gFunc.isIncluded, isFalse);
        expect(gVar.isIncluded, isFalse);
      },
    );

    test('member declarations default to included', () {
      final prop = PropertyDeclaration(
        id: 'p',
        name: 'p',
        source: null,
        availability: const [],
        type: intType,
      );
      final method = MethodDeclaration(
        id: 'm',
        name: 'm',
        source: null,
        availability: const [],
        returnType: intType,
        params: const [],
      );
      final init = InitializerDeclaration(
        id: 'i',
        source: null,
        availability: const [],
        params: const [],
        hasObjCAnnotation: false,
        isOverriding: false,
        throws: false,
        async: false,
        isFailable: false,
      );
      final enumCase = EnumCaseDeclaration(
        id: 'ec',
        name: 'ec',
        source: null,
        availability: const [],
        params: const [],
      );

      expect(prop.isIncluded, isTrue);
      expect(method.isIncluded, isTrue);
      expect(init.isIncluded, isTrue);
      expect(enumCase.isIncluded, isTrue);
    });
  });

  group('ApplyFiltersVisitation member pruning', () {
    test('prunes excluded properties, methods, and initializers on class', () {
      final cls = makeClass(
        'MyClass',
        isIncluded: true,
        properties: [
          makeProp('p1', 'keepProp', intType, isIncluded: true),
          makeProp('p2', 'dropProp', intType, isIncluded: false),
        ],
        methods: [
          makeMethod('m1', 'keepMethod', intType, isIncluded: true),
          makeMethod('m2', 'dropMethod', intType, isIncluded: false),
        ],
        initializers: [
          makeInit('i1', isIncluded: true),
          makeInit(
            'i2',
            params: [Parameter(name: 'x', type: intType)],
            isIncluded: false,
          ),
        ],
      );

      final result = transform(context, [cls]).single as ClassDeclaration;

      expect(result.properties.map((p) => p.name), equals(['keepProp']));
      expect(result.methods.map((m) => m.name), equals(['keepMethod']));
      expect(result.initializers.map((i) => i.id), equals(['i1']));
    });

    test('prunes excluded members on struct and enum including enum cases', () {
      final st = makeStruct(
        'MyStruct',
        isIncluded: true,
        properties: [
          makeProp(
            'sp1',
            'keepProp',
            intType,
            hasSetter: true,
            hasExplicitGetter: false,
            isIncluded: true,
          ),
          makeProp(
            'sp2',
            'dropProp',
            intType,
            hasSetter: true,
            hasExplicitGetter: false,
            isIncluded: false,
          ),
        ],
        methods: [
          makeMethod('sm1', 'keepMethod', intType, isIncluded: true),
          makeMethod('sm2', 'dropMethod', intType, isIncluded: false),
        ],
        initializers: [
          makeInit('si1', isIncluded: true),
          makeInit(
            'si2',
            params: [Parameter(name: 'a', type: intType)],
            isIncluded: false,
          ),
        ],
      );
      final en = makeEnum(
        'MyEnum',
        isIncluded: true,
        cases: [
          makeEnumCase('ec1', 'keepCase', isIncluded: true),
          makeEnumCase('ec2', 'dropCase', isIncluded: false),
        ],
        properties: [
          makeProp('ep1', 'keepProp', intType, isIncluded: true),
          makeProp('ep2', 'dropProp', intType, isIncluded: false),
        ],
        methods: [
          makeMethod('em1', 'keepMethod', intType, isIncluded: true),
          makeMethod('em2', 'dropMethod', intType, isIncluded: false),
        ],
        initializers: [
          makeInit('ei1', isIncluded: true),
          makeInit(
            'ei2',
            params: [Parameter(name: 'b', type: intType)],
            isIncluded: false,
          ),
        ],
      );

      final result = transform(context, [st, en]);
      final classes = result.whereType<ClassDeclaration>().toList();

      final structWrapper = classes.singleWhere(
        (c) => c.name == 'MyStructWrapper',
      );
      expect(structWrapper.properties.map((p) => p.name), equals(['keepProp']));
      expect(structWrapper.methods.map((m) => m.name), equals(['keepMethod']));
      expect(structWrapper.initializers.map((i) => i.id), equals(['si1']));

      final enumWrapper = classes.singleWhere((c) => c.name == 'MyEnumWrapper');
      expect(
        enumWrapper.properties.map((p) => p.name),
        unorderedEquals(['keepCase', 'keepProp']),
      );
      expect(enumWrapper.methods.map((m) => m.name), equals(['keepMethod']));
      expect(enumWrapper.initializers.map((i) => i.id), equals(['ei1']));
    });

    test('prunes excluded members on protocol', () {
      final proto = makeProtocol(
        'MyProtocol',
        properties: [
          makeProp('pp1', 'keepProp', intType, isIncluded: true),
          makeProp('pp2', 'dropProp', intType, isIncluded: false),
        ],
        methods: [
          makeMethod('pm1', 'keepMethod', intType, isIncluded: true),
          makeMethod('pm2', 'dropMethod', intType, isIncluded: false),
        ],
        initializers: [
          makeInit('pi1', isIncluded: true),
          makeInit('pi2', isIncluded: false),
        ],
      );

      visit(context, ApplyFiltersVisitation(), [proto]);

      expect(proto.properties.map((p) => p.name), equals(['keepProp']));
      expect(proto.methods.map((m) => m.name), equals(['keepMethod']));
      expect(proto.initializers.map((i) => i.id), equals(['pi1']));
    });

    test('prunes excluded members on extension', () {
      final cls = makeClass('Host', isIncluded: true);
      final ext = makeExtension(
        cls,
        properties: [
          makeProp(
            'ep1',
            'keepExtProp',
            intType,
            isExtensionMember: true,
            isIncluded: true,
          ),
          makeProp(
            'ep2',
            'dropExtProp',
            intType,
            isExtensionMember: true,
            isIncluded: false,
          ),
        ],
        methods: [
          makeMethod(
            'em1',
            'keepExtMethod',
            intType,
            isExtensionMember: true,
            isIncluded: true,
          ),
          makeMethod(
            'em2',
            'dropExtMethod',
            intType,
            isExtensionMember: true,
            isIncluded: false,
          ),
        ],
        initializers: [
          makeInit('ei1', isExtensionMember: true, isIncluded: true),
          makeInit(
            'ei2',
            params: [Parameter(name: 'x', type: intType)],
            isExtensionMember: true,
            isIncluded: false,
          ),
        ],
      );

      final result = transform(context, [cls, ext]);
      final extResult = result.whereType<ExtensionDeclaration>().single;

      expect(extResult.properties.map((p) => p.name), equals(['keepExtProp']));
      expect(extResult.methods.map((m) => m.name), equals(['keepExtMethod']));
      expect(extResult.initializers.map((i) => i.id), equals(['ei1']));
    });

    test('handles default const empty member lists without throwing', () {
      final cls = ClassDeclaration(
        id: 'c:Const',
        name: 'ConstClass',
        source: null,
        availability: const [],
        isIncluded: true,
      );
      final st = StructDeclaration(
        id: 's:Const',
        name: 'ConstStruct',
        source: null,
        availability: const [],
        isIncluded: true,
      );
      final en = EnumDeclaration(
        id: 'e:Const',
        name: 'ConstEnum',
        source: null,
        availability: const [],
        cases: const [],
        hasCases: false,
        properties: const [],
        methods: const [],
        initializers: const [],
        isIncluded: true,
      );
      final proto = makeProtocol('ConstProtocol');
      final ext = ExtensionDeclaration(
        id: 'ext:Const',
        name: 'ConstClass',
        source: null,
        availability: const [],
        extendedType: cls.asDeclaredType,
      );

      expect(
        () =>
            visit(context, ApplyFiltersVisitation(), [cls, st, en, proto, ext]),
        returnsNormally,
      );
      expect(cls.properties, isEmpty);
      expect(st.methods, isEmpty);
      expect(en.cases, isEmpty);
      expect(proto.initializers, isEmpty);
      expect(ext.methods, isEmpty);
    });

    test('excluded member does not pull in transitive dependency stubs', () {
      final propDep = makeClass('PropDep');
      final methodDep = makeClass('MethodDep');
      final initDep = makeClass('InitDep');
      final caseDep = makeClass('CaseDep');
      final extDep = makeClass('ExtDep');
      final keptDep = makeClass('KeptDep');

      final host = makeClass(
        'Host',
        isIncluded: true,
        properties: [
          makeProp('p1', 'kept', keptDep.asDeclaredType, isIncluded: true),
          makeProp('p2', 'dropped', propDep.asDeclaredType, isIncluded: false),
        ],
        methods: [
          makeMethod(
            'm1',
            'droppedMethod',
            methodDep.asDeclaredType,
            isIncluded: false,
          ),
        ],
        initializers: [
          makeInit(
            'i1',
            params: [Parameter(name: 'd', type: initDep.asDeclaredType)],
            isIncluded: false,
          ),
        ],
      );
      final en = makeEnum(
        'HostEnum',
        isIncluded: true,
        cases: [
          makeEnumCase('c1', 'plain', isIncluded: true),
          makeEnumCase(
            'c2',
            'droppedPayload',
            params: [
              EnumCaseParam(name: 'value', type: caseDep.asDeclaredType),
            ],
            isIncluded: false,
          ),
        ],
      );
      final ext = makeExtension(
        host,
        methods: [
          makeMethod(
            'em1',
            'keptExt',
            intType,
            isExtensionMember: true,
            isIncluded: true,
          ),
          makeMethod(
            'em2',
            'droppedExt',
            extDep.asDeclaredType,
            isExtensionMember: true,
            isIncluded: false,
          ),
        ],
      );

      final result = transform(context, [
        host,
        en,
        ext,
        keptDep,
        propDep,
        methodDep,
        initDep,
        caseDep,
        extDep,
      ]);

      final classNames = result
          .whereType<ClassDeclaration>()
          .map((c) => c.name)
          .toList();
      expect(
        classNames,
        unorderedEquals(['HostWrapper', 'HostEnumWrapper', 'KeptDepWrapper']),
      );
    });
  });

  group('nested compound filtering', () {
    test('outer excluded and inner included stubs outer and prunes inner', () {
      final hiddenDep = makeClass('HiddenDep');
      final inner = makeClass(
        'Inner',
        isIncluded: true,
        methods: [
          makeMethod('im1', 'keep', intType, isIncluded: true),
          makeMethod(
            'im2',
            'drop',
            hiddenDep.asDeclaredType,
            isIncluded: false,
          ),
        ],
      );
      final outer = makeClass(
        'Outer',
        isIncluded: false,
        methods: [makeMethod('om1', 'outerMethod', intType)],
        nestedDeclarations: [inner],
      );
      inner.nestingParent = outer;

      final result = transform(context, [outer, hiddenDep]);
      final classes = result.whereType<ClassDeclaration>().toList();

      expect(classes.map((c) => c.name), equals(['OuterWrapper']));
      final outerWrapper = classes.single;
      expect(outerWrapper.isStub, isTrue);
      expect(outerWrapper.methods, isEmpty);

      final innerWrapper =
          outerWrapper.nestedDeclarations.single as ClassDeclaration;
      expect(innerWrapper.name, equals('InnerWrapper'));
      expect(innerWrapper.isStub, isFalse);
      expect(innerWrapper.methods.map((m) => m.name), equals(['keep']));
    });

    test(
      'outer included and inner excluded stubs inner without leaking deps',
      () {
        final innerDep = makeClass('InnerDep');
        final inner = makeClass(
          'Inner',
          isIncluded: false,
          methods: [makeMethod('im1', 'innerMethod', innerDep.asDeclaredType)],
        );
        final outer = makeClass(
          'Outer',
          isIncluded: true,
          methods: [
            makeMethod('om1', 'keepOuter', intType, isIncluded: true),
            makeMethod('om2', 'dropOuter', intType, isIncluded: false),
          ],
          nestedDeclarations: [inner],
        );
        inner.nestingParent = outer;

        final result = transform(context, [outer, innerDep]);
        final classes = result.whereType<ClassDeclaration>().toList();
        expect(classes.map((c) => c.name), equals(['OuterWrapper']));

        final outerWrapper = classes.single;
        expect(outerWrapper.isStub, isFalse);
        expect(outerWrapper.methods.map((m) => m.name), equals(['keepOuter']));
        final innerWrapper =
            outerWrapper.nestedDeclarations.single as ClassDeclaration;
        expect(innerWrapper.name, equals('InnerWrapper'));
        expect(innerWrapper.isStub, isTrue);
        expect(innerWrapper.methods, isEmpty);
      },
    );

    test('prunes excluded enum case on nested enum inside compound', () {
      final droppedDep = makeClass('DroppedDep');
      final nestedEnum = makeEnum(
        'NestedEnum',
        isIncluded: true,
        cases: [
          makeEnumCase('ec1', 'keepCase', isIncluded: true),
          makeEnumCase(
            'ec2',
            'dropCase',
            params: [
              EnumCaseParam(name: 'dep', type: droppedDep.asDeclaredType),
            ],
            isIncluded: false,
          ),
        ],
      );
      final outer = makeClass(
        'Outer',
        isIncluded: true,
        nestedDeclarations: [nestedEnum],
      );
      nestedEnum.nestingParent = outer;

      final result = transform(context, [outer, droppedDep]);
      final classes = result.whereType<ClassDeclaration>().toList();

      expect(classes.map((c) => c.name), equals(['OuterWrapper']));
      final nestedWrapper =
          classes.single.nestedDeclarations.single as ClassDeclaration;
      expect(nestedWrapper.name, equals('NestedEnumWrapper'));
      expect(nestedWrapper.isStub, isFalse);
      expect(nestedWrapper.properties.map((p) => p.name), equals(['keepCase']));
      expect(nestedWrapper.methods, isEmpty);
    });
  });

  group('extension filtering with per-node flags', () {
    test('target included and includeExtensions true includes extension', () {
      final cls = makeClass(
        'Target',
        isIncluded: true,
        includeExtensions: true,
      );
      final ext = makeExtension(
        cls,
        methods: [makeMethod('em1', 'extFn', intType, isExtensionMember: true)],
      );

      final result = transform(context, [ext, cls]);
      final extensions = result.whereType<ExtensionDeclaration>().toList();

      expect(extensions, hasLength(1));
      expect(extensions.single.methods.map((m) => m.name), equals(['extFn']));
    });

    test('target included and includeExtensions false excludes extension', () {
      final extDep = makeClass('ExtDep');
      final cls = makeClass(
        'Target',
        isIncluded: true,
        includeExtensions: false,
      );
      final ext = makeExtension(
        cls,
        methods: [
          makeMethod(
            'em1',
            'extFn',
            extDep.asDeclaredType,
            isExtensionMember: true,
          ),
        ],
      );

      final result = transform(context, [ext, cls, extDep]);

      expect(result.whereType<ExtensionDeclaration>(), isEmpty);
      expect(
        result.whereType<ClassDeclaration>().map((c) => c.name),
        equals(['TargetWrapper']),
      );
    });

    test('target included, includeExtensions false, ext isIncluded true '
        'includes ext', () {
      final cls = makeClass(
        'Target',
        isIncluded: true,
        includeExtensions: false,
      );
      final ext = makeExtension(
        cls,
        isIncluded: true,
        methods: [makeMethod('em1', 'extFn', intType, isExtensionMember: true)],
      );

      final result = transform(context, [ext, cls]);
      final extensions = result.whereType<ExtensionDeclaration>().toList();

      expect(extensions, hasLength(1));
      expect(extensions.single.methods.map((m) => m.name), equals(['extFn']));
    });

    test(
      'target excluded and ext isIncluded true includes ext and stubs target',
      () {
        final targetDep = makeClass('TargetDep');
        final extDep = makeClass('ExtDep');
        final cls = makeClass(
          'Target',
          isIncluded: false,
          properties: [makeProp('tp1', 'hidden', targetDep.asDeclaredType)],
        );
        final ext = makeExtension(
          cls,
          isIncluded: true,
          methods: [
            makeMethod(
              'em1',
              'extFn',
              extDep.asDeclaredType,
              isExtensionMember: true,
            ),
          ],
        );

        final result = transform(context, [ext, cls, targetDep, extDep]);
        final classes = result.whereType<ClassDeclaration>().toList();

        expect(
          classes.map((c) => c.name),
          unorderedEquals(['TargetWrapper', 'ExtDepWrapper']),
        );
        final targetWrapper = classes.singleWhere(
          (c) => c.name == 'TargetWrapper',
        );
        expect(targetWrapper.isStub, isTrue);
        expect(targetWrapper.properties, isEmpty);

        final extensions = result.whereType<ExtensionDeclaration>().toList();
        expect(extensions, hasLength(1));
        expect(extensions.single.extendedType.declaration, same(targetWrapper));
        expect(extensions.single.methods.map((m) => m.name), equals(['extFn']));
      },
    );

    test('target excluded, ext isIncluded true, all ext members excluded '
        'skips ext and does not orphan-stub target', () {
      final extDep = makeClass('ExtDep');
      final cls = makeClass('Target', isIncluded: false);
      final ext = makeExtension(
        cls,
        isIncluded: true,
        methods: [
          makeMethod(
            'em1',
            'dropped',
            extDep.asDeclaredType,
            isExtensionMember: true,
            isIncluded: false,
          ),
        ],
      );

      final result = transform(context, [ext, cls, extDep]);

      expect(result, isEmpty);
    });

    test('target included, includeExtensions true, all ext members excluded '
        'omits empty extension', () {
      final extDep = makeClass('ExtDep');
      final cls = makeClass('Target', isIncluded: true);
      final ext = makeExtension(
        cls,
        methods: [
          makeMethod(
            'em1',
            'dropped',
            extDep.asDeclaredType,
            isExtensionMember: true,
            isIncluded: false,
          ),
        ],
      );

      final result = transform(context, [ext, cls, extDep]);

      expect(result.whereType<ExtensionDeclaration>(), isEmpty);
      expect(
        result.whereType<ClassDeclaration>().map((c) => c.name),
        equals(['TargetWrapper']),
      );
    });

    test('built-in extension targeting non-built-in class is ignored', () {
      final cls = makeClass('Target', isIncluded: false);
      final ext = makeExtension(
        cls,
        source: builtInInputConfig,
        isIncluded: true,
        methods: [makeMethod('em1', 'extFn', intType, isExtensionMember: true)],
      );

      final result = transform(context, [ext, cls]);

      expect(result, isEmpty);
    });

    test(
      'ext isIncluded true on BuiltInDeclaration target is safely ignored',
      () {
        final ext = makeExtension(
          intType.declaration,
          isIncluded: true,
          methods: [
            makeMethod('em1', 'extFn', intType, isExtensionMember: true),
          ],
        );

        final result = transform(context, [ext]);

        expect(result, isEmpty);
      },
    );

    test(
      'ext isIncluded true on built-in compound target is safely ignored',
      () {
        final builtInClass = makeClass(
          'BuiltInHost',
          source: builtInInputConfig,
          isIncluded: true,
        );
        final ext = makeExtension(
          builtInClass,
          isIncluded: true,
          methods: [
            makeMethod('em1', 'extFn', intType, isExtensionMember: true),
          ],
        );

        final result = transform(context, [ext, builtInClass]);

        expect(result, isEmpty);
      },
    );
  });

  group('interaction with SynthesizeImplicitStructInitializersVisitation', () {
    test(
      'excluding synthesized implicit struct initializer works after pre-pass',
      () {
        final struct = makeStruct(
          'Point',
          isIncluded: true,
          properties: [
            makeProp(
              's:Point:x',
              'x',
              intType,
              hasSetter: true,
              hasExplicitGetter: false,
            ),
          ],
        );

        // Run pre-pass so the implicit init exists to be marked excluded.
        visit(context, SynthesizeImplicitStructInitializersVisitation(), [
          struct,
        ]);
        expect(struct.initializers, hasLength(1));
        struct.initializers.single.isIncluded = false;

        final result = transform(context, [struct]).single as ClassDeclaration;

        expect(result.initializers, isEmpty);
        expect(result.properties.map((p) => p.name), equals(['x']));
      },
    );

    test('excluding an explicit struct initializer does not trigger implicit '
        'initializer synthesis', () {
      final struct = makeStruct(
        'Point',
        isIncluded: true,
        properties: [
          makeProp(
            's:Point:x',
            'x',
            intType,
            hasSetter: true,
            hasExplicitGetter: false,
          ),
        ],
        initializers: [makeInit('s:Point:explicit_init', isIncluded: false)],
      );

      final result = transform(context, [struct]).single as ClassDeclaration;

      expect(result.initializers, isEmpty);
      expect(result.properties.map((p) => p.name), equals(['x']));
    });

    test('excluding a stored property keeps full synthesized memberwise init '
        'parameter list', () {
      final struct = makeStruct(
        'Point',
        isIncluded: true,
        properties: [
          makeProp(
            's:Point:x',
            'x',
            intType,
            hasSetter: true,
            hasExplicitGetter: false,
            isIncluded: true,
          ),
          makeProp(
            's:Point:y',
            'y',
            intType,
            hasSetter: true,
            hasExplicitGetter: false,
            isIncluded: false,
          ),
        ],
      );

      final result = transform(context, [struct]).single as ClassDeclaration;

      expect(result.properties.map((p) => p.name), equals(['x']));
      expect(result.initializers, hasLength(1));
      expect(
        result.initializers.single.params.map((p) => p.name),
        equals(['x', 'y']),
      );
    });
  });

  group('top-level global inclusion', () {
    test('includes top-level globals via per-node isIncluded flags', () {
      final keepFunc = makeGlobalFunc('keepFunc', isIncluded: true);
      final dropFunc = makeGlobalFunc('dropFunc', isIncluded: false);
      final keepVar = makeGlobalVar('keepVar', isIncluded: true);
      final dropVar = makeGlobalVar('dropVar', isIncluded: false);

      final result = transform(context, [keepFunc, dropFunc, keepVar, dropVar]);
      final globalsWrapper = result.single as ClassDeclaration;

      expect(
        globalsWrapper.methods.map((m) => m.name),
        equals(['keepFuncWrapper']),
      );
      expect(
        globalsWrapper.properties.map((p) => p.name),
        equals(['keepVarWrapper']),
      );
    });
  });

  group('transform with visitors', () {
    test('runs multiple visitors sequentially so later visitors observe '
        'earlier mutations', () {
      final clsA = makeClass('ClassA');
      final clsB = makeClass('ClassB');

      final observedInSecond = <String, bool>{};
      final result = transform(
        context,
        [clsA, clsB],
        visitors: [
          public_ast.Visitor(
            classDecl: (c) {
              if (c.name == 'ClassA') c.isIncluded = true;
            },
          ),
          public_ast.Visitor(
            classDecl: (c) {
              observedInSecond[c.name] = c.isIncluded;
              if (c.name == 'ClassB') c.isIncluded = true;
            },
          ),
        ],
      );

      expect(observedInSecond, equals({'ClassA': true, 'ClassB': false}));
      expect(
        result.whereType<ClassDeclaration>().map((c) => c.name),
        unorderedEquals(['ClassAWrapper', 'ClassBWrapper']),
      );
    });

    test('runs visitors after SynthesizeImplicitStructInitializersVisitation '
        'so synthesized struct initializers can be excluded', () {
      final struct = makeStruct(
        'Point',
        properties: [
          makeProp(
            's:Point:x',
            'x',
            intType,
            hasSetter: true,
            hasExplicitGetter: false,
          ),
        ],
      );

      var sawSynthesizedInit = false;
      final result =
          transform(
                context,
                [struct],
                visitors: [
                  public_ast.Visitor(
                    struct: (s) => s.isIncluded = true,
                    initializer: (i) {
                      sawSynthesizedInit = true;
                      i.isIncluded = false;
                    },
                  ),
                ],
              ).single
              as ClassDeclaration;

      expect(sawSynthesizedInit, isTrue);
      expect(result.initializers, isEmpty);
      expect(result.properties.map((p) => p.name), equals(['x']));
    });

    test('runs visitors before ApplyFiltersVisitation so excluded members do '
        'not pull in dependencies', () {
      final keptDep = makeClass('KeptDep');
      final droppedDep = makeClass('DroppedDep');
      final host = makeClass(
        'Host',
        properties: [
          makeProp('p1', 'keep', keptDep.asDeclaredType),
          makeProp('p2', 'drop', droppedDep.asDeclaredType),
        ],
      );

      final result = transform(
        context,
        [host, keptDep, droppedDep],
        visitors: [
          public_ast.Visitor(
            classDecl: (c) {
              if (c.name == 'Host') c.isIncluded = true;
            },
            property: (p) {
              if (p.name == 'drop') p.isIncluded = false;
            },
          ),
        ],
      );

      final classes = result.whereType<ClassDeclaration>().toList();
      expect(
        classes.map((c) => c.name),
        unorderedEquals(['HostWrapper', 'KeptDepWrapper']),
      );
      final hostWrapper = classes.singleWhere((c) => c.name == 'HostWrapper');
      expect(hostWrapper.properties.map((p) => p.name), equals(['keep']));
    });

    test('does not expose built-in declarations to visitors', () {
      final userClass = makeClass('UserClass');
      final builtInClass = makeClass(
        'BuiltInClass',
        source: builtInInputConfig,
      );
      final builtInFunc = makeGlobalFunc(
        'builtInFunc',
        source: builtInInputConfig,
      );
      final builtInVar = makeGlobalVar(
        'builtInVar',
        source: builtInInputConfig,
      );

      final visitedNames = <String>[];
      final result = transform(
        context,
        [userClass, builtInClass, builtInFunc, builtInVar],
        visitors: [
          public_ast.Visitor(
            classDecl: (c) {
              visitedNames.add(c.name);
              c.isIncluded = true;
            },
            func: (f) {
              visitedNames.add(f.name);
              f.isIncluded = true;
            },
            global: (g) {
              visitedNames.add(g.name);
              g.isIncluded = true;
            },
          ),
        ],
      );

      expect(visitedNames, equals(['UserClass']));
      expect(builtInClass.isIncluded, isFalse);
      expect(builtInFunc.isIncluded, isFalse);
      expect(builtInVar.isIncluded, isFalse);
      expect(
        result.whereType<ClassDeclaration>().map((c) => c.name),
        equals(['UserClassWrapper']),
      );
    });
  });
}
