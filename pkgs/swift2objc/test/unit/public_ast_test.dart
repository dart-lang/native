// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'package:swift2objc/src/ast/ast.dart' as internal;
import 'package:swift2objc/src/public_ast/public_ast.dart' show buildPublicAst;
import 'package:swift2objc/swift2objc.dart';
import 'package:test/test.dart';

import 'ast_test_utils.dart';

final class _RecordingVisitor extends Visitor {
  final List<String> log = [];

  _RecordingVisitor() : super.base();

  @override
  void visitClassDecl(ClassDecl node) =>
      log.add('ClassDecl:${node.originalName}');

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
      log.add('Initializer:${node.originalName}');

  @override
  void visitEnumCase(EnumCase node) => log.add('EnumCase:${node.originalName}');

  @override
  void visitParam(Param node) => log.add('Param:${node.originalName}');
}

final class _CompoundOnlyVisitor extends Visitor {
  final List<String> log = [];

  _CompoundOnlyVisitor() : super.base();

  @override
  void visitCompound(Compound node) => log.add('Compound:${node.originalName}');
}

final class _CompoundAndStructVisitor extends Visitor {
  final List<String> log = [];

  _CompoundAndStructVisitor() : super.base();

  @override
  void visitCompound(Compound node) => log.add('Compound:${node.originalName}');

  @override
  void visitStruct(Struct node) => log.add('Struct:${node.originalName}');
}

void _noopCompound(Compound _) {}

class _SampleFixture {
  final internal.ClassDeclaration innerClass;
  final internal.PropertyDeclaration prop;
  final internal.InitializerDeclaration initDecl;
  final internal.InitializerDeclaration asyncInitDecl;
  final internal.MethodDeclaration method;
  final internal.MethodDeclaration operatorMethod;
  final internal.ClassDeclaration outerClass;
  final internal.ExtensionDeclaration extDecl;
  final internal.EnumCaseDeclaration enumCase;
  final internal.EnumCaseDeclaration unlabeledEnumCase;
  final internal.EnumDeclaration enumDecl;
  final internal.StructDeclaration structDecl;
  final internal.GlobalFunctionDeclaration funcDecl;
  final internal.GlobalVariableDeclaration globalDecl;
  final List<AstNode> roots;

  _SampleFixture._({
    required this.innerClass,
    required this.prop,
    required this.initDecl,
    required this.asyncInitDecl,
    required this.method,
    required this.operatorMethod,
    required this.outerClass,
    required this.extDecl,
    required this.enumCase,
    required this.unlabeledEnumCase,
    required this.enumDecl,
    required this.structDecl,
    required this.funcDecl,
    required this.globalDecl,
    required this.roots,
  });

  factory _SampleFixture() {
    final innerClass = makeClass('Inner');
    final prop = internal.PropertyDeclaration(
      id: 's:Outer:prop',
      name: 'prop',
      source: null,
      availability: const [],
      type: internal.intType,
      hasSetter: true,
      isStatic: true,
      async: true,
    );
    final initDecl = internal.InitializerDeclaration(
      id: 's:Outer:0_init',
      source: null,
      availability: const [],
      params: [internal.Parameter(name: 'x', type: internal.intType)],
      hasObjCAnnotation: false,
      isOverriding: false,
      throws: true,
      async: false,
      isFailable: true,
    );
    final asyncInitDecl = internal.InitializerDeclaration(
      id: 's:Outer:1_asyncInit',
      source: null,
      availability: const [],
      params: [],
      hasObjCAnnotation: false,
      isOverriding: false,
      throws: false,
      async: true,
      isFailable: false,
    );
    final method = internal.MethodDeclaration(
      id: 's:Outer:0_greet',
      name: 'greet',
      source: null,
      availability: const [],
      returnType: internal.voidType,
      params: [internal.Parameter(name: 'to', type: internal.stringType)],
      isStatic: true,
      throws: true,
      async: true,
    );
    final operatorMethod = internal.MethodDeclaration(
      id: 's:Outer:1_plus',
      name: '+',
      source: null,
      availability: const [],
      returnType: internal.intType,
      params: [
        internal.Parameter(name: 'lhs', type: internal.intType),
        internal.Parameter(name: 'rhs', type: internal.intType),
      ],
      isStatic: true,
      isOperator: true,
    );
    final outerClass = makeClass(
      'Outer',
      properties: [prop],
      initializers: [asyncInitDecl, initDecl],
      methods: [operatorMethod, method],
      nestedDeclarations: [innerClass],
    );
    innerClass.nestingParent = outerClass;

    final extProp = makeProp(
      's:Outer:extProp',
      'extProp',
      internal.intType,
      isExtensionMember: true,
    );
    final extInit = makeInit('s:Outer:extInit', isExtensionMember: true);
    final extMethod = makeMethod(
      's:Outer:extFn',
      'extFn',
      internal.voidType,
      isExtensionMember: true,
    );
    final extDecl = makeExtension(
      outerClass,
      properties: [extProp],
      initializers: [extInit],
      methods: [extMethod],
    );

    final enumCase = makeEnumCase(
      's:MyEnum:0_val',
      'val',
      params: [internal.EnumCaseParam(name: 'code', type: internal.intType)],
    );
    final unlabeledEnumCase = makeEnumCase(
      's:MyEnum:1_raw',
      'raw',
      params: [internal.EnumCaseParam(name: '', type: internal.stringType)],
    );
    final enumDecl = makeEnum('MyEnum', cases: [unlabeledEnumCase, enumCase]);
    final structDecl = makeStruct('Point');
    final protocolDecl = makeProtocol('IgnoredProtocol');
    final typealiasDecl = internal.TypealiasDeclaration(
      id: 'ta:Alias',
      name: 'Alias',
      source: null,
      availability: const [],
      target: internal.intType,
    );

    final funcDecl = internal.GlobalFunctionDeclaration(
      id: 'gf:doWork',
      name: 'doWork',
      source: null,
      availability: const [],
      params: [internal.Parameter(name: 'n', type: internal.intType)],
      returnType: internal.voidType,
      throws: true,
      async: true,
    );
    final globalDecl = internal.GlobalVariableDeclaration(
      id: 'gv:version',
      name: 'version',
      source: null,
      availability: const [],
      type: internal.intType,
      isConstant: true,
      throws: true,
      async: true,
    );

    final roots = buildPublicAst([
      ...internal.builtInDeclarations,
      protocolDecl,
      typealiasDecl,
      extDecl, // Intentionally before outerClass.
      globalDecl,
      funcDecl,
      structDecl,
      enumDecl,
      outerClass,
    ]);

    return _SampleFixture._(
      innerClass: innerClass,
      prop: prop,
      initDecl: initDecl,
      asyncInitDecl: asyncInitDecl,
      method: method,
      operatorMethod: operatorMethod,
      outerClass: outerClass,
      extDecl: extDecl,
      enumCase: enumCase,
      unlabeledEnumCase: unlabeledEnumCase,
      enumDecl: enumDecl,
      structDecl: structDecl,
      funcDecl: funcDecl,
      globalDecl: globalDecl,
      roots: roots,
    );
  }

  ClassDecl get outer => roots.whereType<ClassDecl>().single;
  ClassDecl get inner => outer.nestedDeclarations.single as ClassDecl;
  Extension get ext => roots.whereType<Extension>().single;
  EnumClass get myEnum => roots.whereType<EnumClass>().single;
  Struct get point => roots.whereType<Struct>().single;
  Func get func => roots.whereType<Func>().single;
  Global get global => roots.whereType<Global>().single;
}

void main() {
  group('buildPublicAst', () {
    test('filters built-ins and unsupported declarations, sorts roots, and '
        'exposes defaults and metadata', () {
      final f = _SampleFixture();

      // Protocol, typealias, and built-ins are filtered out.
      expect(f.roots, hasLength(6));

      // Roots are deterministically sorted by ID.
      expect(
        f.roots.map(
          (n) => switch (n) {
            final DeclNode d => d.usr,
            final Extension e => e.usr,
            _ => '',
          },
        ),
        [
          'c:Outer',
          'c:Outer:ext',
          'e:MyEnum',
          'gf:doWork',
          'gv:version',
          's:Point',
        ],
      );

      // Default inclusion flags
      expect(f.outer.isIncluded, isFalse);
      expect(f.outer.includeExtensions, isTrue);
      expect(f.inner.isIncluded, isFalse);
      expect(f.ext.isIncluded, isFalse);
      expect(f.myEnum.isIncluded, isFalse);
      expect(f.point.isIncluded, isFalse);
      expect(f.func.isIncluded, isFalse);
      expect(f.global.isIncluded, isFalse);

      expect(f.outer.properties.single.isIncluded, isTrue);
      expect(f.outer.initializers.first.isIncluded, isTrue);
      expect(f.outer.methods.first.isIncluded, isTrue);
      expect(f.ext.properties.single.isIncluded, isTrue);
      expect(f.ext.initializers.single.isIncluded, isTrue);
      expect(f.ext.methods.single.isIncluded, isTrue);
      expect(f.myEnum.cases.first.isIncluded, isTrue);

      // Names and metadata getters
      expect(f.outer.originalName, 'Outer');
      expect(f.outer.name, 'Outer');
      expect(f.point.name, 'Point');
      expect(f.myEnum.name, 'MyEnum');
      expect(f.func.name, 'doWork');
      expect(f.func.throws, isTrue);
      expect(f.func.isAsync, isTrue);
      expect(f.global.name, 'version');
      expect(f.global.isConstant, isTrue);
      expect(f.global.throws, isTrue);
      expect(f.global.isAsync, isTrue);

      final publicProp = f.outer.properties.single;
      expect(publicProp.name, 'prop');
      expect(publicProp.isStatic, isTrue);
      expect(publicProp.isConstant, isFalse);
      expect(publicProp.hasSetter, isTrue);
      expect(publicProp.throws, isFalse);
      expect(publicProp.isAsync, isTrue);

      // Initializers are deterministically sorted by ID.
      expect(f.outer.initializers[0].usr, 's:Outer:0_init');
      expect(f.outer.initializers[0].originalName, 'init');
      expect(f.outer.initializers[0].name, 'init');
      expect(f.outer.initializers[0].params.map((p) => p.originalName), ['x']);
      expect(f.outer.initializers[0].isFailable, isTrue);
      expect(f.outer.initializers[0].throws, isTrue);
      expect(f.outer.initializers[0].isAsync, isFalse);
      expect(f.outer.initializers[1].usr, 's:Outer:1_asyncInit');
      expect(f.outer.initializers[1].originalName, 'init');
      expect(f.outer.initializers[1].params, isEmpty);
      expect(f.outer.initializers[1].isAsync, isTrue);

      // Regular method and operator method
      final greet = f.outer.methods[0];
      expect(greet.originalName, 'greet');
      expect(greet.name, 'greet');
      expect(greet.params.map((p) => p.originalName), ['to']);
      expect(greet.isStatic, isTrue);
      expect(greet.isOperator, isFalse);
      expect(greet.throws, isTrue);
      expect(greet.isAsync, isTrue);

      final plus = f.outer.methods[1];
      expect(plus.originalName, '+');
      expect(plus.name, '+');
      expect(plus.params.map((p) => p.originalName), ['lhs', 'rhs']);
      expect(plus.isStatic, isTrue);
      expect(plus.isOperator, isTrue);

      // Labeled and unlabeled enum case associated values
      expect(f.myEnum.cases[0].name, 'val');
      expect(f.myEnum.cases[0].params.single.name, 'code');
      expect(f.myEnum.cases[1].name, 'raw');
      expect(f.myEnum.cases[1].params.single.originalName, '');
      expect(f.myEnum.cases[1].params.single.name, '');
    });

    test('sets parent links and shares Extension.extendedType instance', () {
      final f = _SampleFixture();

      expect(f.outer.parent, isNull);
      expect(f.inner.parent, same(f.outer));
      expect(f.ext.extendedType, same(f.outer));
      expect(f.outer.properties.single.parent, same(f.outer));
      expect(f.outer.initializers.first.parent, same(f.outer));
      expect(f.outer.methods.first.parent, same(f.outer));
      expect(
        f.outer.methods.first.params.single.parent,
        same(f.outer.methods.first),
      );
      expect(f.ext.properties.single.parent, same(f.ext));
      expect(f.ext.initializers.single.parent, same(f.ext));
      expect(f.ext.methods.single.parent, same(f.ext));
      expect(f.myEnum.cases.first.parent, same(f.myEnum));
      expect(
        f.myEnum.cases.first.params.single.parent,
        same(f.myEnum.cases.first),
      );
    });

    test('preserves 3-level nesting parent chain (A -> B -> C)', () {
      final declC = makeClass('C');
      final declB = makeStruct('B', nestedDeclarations: [declC]);
      declC.nestingParent = declB;
      final declA = makeClass('A', nestedDeclarations: [declB]);
      declB.nestingParent = declA;

      final roots = buildPublicAst([declC, declB, declA]);

      expect(roots, hasLength(1));
      final nodeA = roots.single as ClassDecl;
      final nodeB = nodeA.nestedDeclarations.single as Struct;
      final nodeC = nodeB.nestedDeclarations.single as ClassDecl;

      expect(nodeA.parent, isNull);
      expect(nodeB.parent, same(nodeA));
      expect(nodeC.parent, same(nodeB));
    });

    test('skips built-in, unsupported, and dangling extension targets and '
        'preserves parent for flat nested declarations', () {
      final builtInExt = makeExtension(
        internal.objectType.declaration,
        methods: [
          makeMethod(
            's:NSObject:extFn',
            'extFn',
            internal.voidType,
            isExtensionMember: true,
          ),
        ],
      );
      final protocol = makeProtocol('Proto');
      final protocolExt = makeExtension(
        protocol,
        methods: [
          makeMethod(
            'p:Proto:extFn',
            'extFn',
            internal.voidType,
            isExtensionMember: true,
          ),
        ],
      );
      final missingClass = makeClass('Missing');
      final danglingExt = makeExtension(
        missingClass,
        methods: [
          makeMethod(
            'c:Missing:extFn',
            'extFn',
            internal.voidType,
            isExtensionMember: true,
          ),
        ],
      );

      final innerClass = internal.ClassDeclaration(
        id: 's:0_Inner',
        name: 'Inner',
        source: null,
        availability: const [],
      );
      final outerClass = internal.ClassDeclaration(
        id: 's:1_Outer',
        name: 'Outer',
        source: null,
        availability: const [],
        nestedDeclarations: [innerClass],
      );
      innerClass.nestingParent = outerClass;

      final nestedExt = makeExtension(
        innerClass,
        methods: [
          makeMethod(
            's:0_Inner:extFn',
            'extFn',
            internal.voidType,
            isExtensionMember: true,
          ),
        ],
      );

      // Pass innerClass and its extension before outerClass (with an earlier
      // ID) to verify nested compounds are never cached with a null parent or
      // duplicated as top-level roots, and omit missingClass to verify
      // dangling extensions are skipped instead of creating detached nodes.
      final roots = buildPublicAst([
        builtInExt,
        protocol,
        protocolExt,
        danglingExt,
        nestedExt,
        innerClass,
        outerClass,
      ]);

      expect(roots, hasLength(2));
      final ext = roots.whereType<Extension>().single;
      final outer = roots.whereType<ClassDecl>().single;
      expect(outer.originalName, 'Outer');
      expect(outer.parent, isNull);
      expect(outer.nestedDeclarations, hasLength(1));
      final inner = outer.nestedDeclarations.single;
      expect(inner.originalName, 'Inner');
      expect(inner.parent, same(outer));
      expect(ext.extendedType, same(inner));
    });

    test(
      'deterministically sorts nested compounds, members, and enum cases',
      () {
        final childB = internal.StructDeclaration(
          id: 's:B',
          name: 'B',
          source: null,
          availability: const [],
        );
        final childA = internal.StructDeclaration(
          id: 's:A',
          name: 'A',
          source: null,
          availability: const [],
        );
        final enumDecl = makeEnum(
          'OrderEnum',
          cases: [
            makeEnumCase('e:OrderEnum:z', 'z'),
            makeEnumCase('e:OrderEnum:a', 'a'),
          ],
          properties: [
            makeProp('e:OrderEnum:p2', 'p2', internal.intType),
            makeProp('e:OrderEnum:p1', 'p1', internal.intType),
          ],
          methods: [
            makeMethod('e:OrderEnum:m2', 'm2', internal.voidType),
            makeMethod('e:OrderEnum:m1', 'm1', internal.voidType),
          ],
          nestedDeclarations: [childB, childA],
        );
        childA.nestingParent = enumDecl;
        childB.nestingParent = enumDecl;

        final roots = buildPublicAst([enumDecl]);
        final node = roots.single as EnumClass;

        expect(node.cases.map((c) => c.originalName), ['a', 'z']);
        expect(node.properties.map((p) => p.originalName), ['p1', 'p2']);
        expect(node.methods.map((m) => m.originalName), ['m1', 'm2']);
        expect(node.nestedDeclarations.map((n) => n.originalName), ['A', 'B']);
      },
    );

    test('deterministically sorts roots with mixed null and non-null '
        'lineNumbers regardless of input order', () {
      // With an intransitive comparator that compares lineNumber only when both
      // are non-null and falls back to id otherwise, these three declarations
      // form a cycle: a < b (by id), b < c (by id), c < a (by lineNumber).
      final declA = internal.GlobalVariableDeclaration(
        id: 'a',
        name: 'a',
        source: null,
        lineNumber: 20,
        availability: const [],
        type: internal.intType,
        isConstant: true,
        throws: false,
        async: false,
      );
      final declB = internal.ClassDeclaration(
        id: 'b',
        name: 'b',
        source: null,
        lineNumber: null,
        availability: const [],
      );
      final declC = internal.GlobalVariableDeclaration(
        id: 'c',
        name: 'c',
        source: null,
        lineNumber: 10,
        availability: const [],
        type: internal.intType,
        isConstant: true,
        throws: false,
        async: false,
      );

      List<String> rootUsrs(List<internal.Declaration> input) =>
          buildPublicAst(input).map((n) => (n as DeclNode).usr).toList();

      const expected = ['c', 'a', 'b'];
      for (final permutation in [
        [declA, declB, declC],
        [declA, declC, declB],
        [declB, declA, declC],
        [declB, declC, declA],
        [declC, declA, declB],
        [declC, declB, declA],
      ]) {
        expect(
          rootUsrs(permutation),
          expected,
          reason:
              'input order ${permutation.map((d) => d.id).toList()} should '
              'sort non-null lineNumbers ascending before null',
        );
      }
    });

    test('exposes HasMembers hierarchy and tightened parent types', () {
      final f = _SampleFixture();

      // Both Compound and Extension implement/extend HasMembers.
      final containers = <HasMembers>[f.outer, f.point, f.myEnum, f.ext];
      expect(containers.map((c) => c.usr), [
        'c:Outer',
        's:Point',
        'e:MyEnum',
        'c:Outer:ext',
      ]);
      expect(containers.map((c) => c.isIncluded), [false, false, false, false]);
      for (final container in containers) {
        container.isIncluded = true;
      }
      expect(containers.map((c) => c.isIncluded), [true, true, true, true]);
      expect(containers.map((c) => c.properties.length), [1, 0, 0, 1]);
      expect(containers.map((c) => c.methods.length), [2, 0, 0, 1]);
      expect(containers.map((c) => c.initializers.length), [2, 0, 0, 1]);

      // Member parent getters are statically typed as HasMembers.
      final memberParents = <HasMembers>[
        f.outer.properties.single.parent,
        f.outer.initializers.first.parent,
        f.outer.methods.first.parent,
        f.ext.properties.single.parent,
        f.ext.initializers.single.parent,
        f.ext.methods.single.parent,
      ];
      expect(memberParents, [
        same(f.outer),
        same(f.outer),
        same(f.outer),
        same(f.ext),
        same(f.ext),
        same(f.ext),
      ]);

      // Param.parent is statically typed as DeclNode.
      final paramParents = <DeclNode>[
        f.func.params.single.parent,
        f.outer.methods.first.params.single.parent,
        f.outer.initializers.first.params.single.parent,
        f.myEnum.cases.first.params.single.parent,
      ];
      expect(paramParents, [
        same(f.func),
        same(f.outer.methods.first),
        same(f.outer.initializers.first),
        same(f.myEnum.cases.first),
      ]);
    });

    test('AST list properties are unmodifiable', () {
      void expectUnmodifiable<T>(List<T> list) {
        expect(() => list.add(list.first), throwsUnsupportedError);
        expect(list.clear, throwsUnsupportedError);
      }

      final f = _SampleFixture();
      expectUnmodifiable(f.outer.properties);
      expectUnmodifiable(f.outer.methods);
      expectUnmodifiable(f.outer.initializers);
      expectUnmodifiable(f.outer.nestedDeclarations);
      expectUnmodifiable(f.ext.properties);
      expectUnmodifiable(f.ext.methods);
      expectUnmodifiable(f.ext.initializers);
      expectUnmodifiable(f.myEnum.cases);
      expectUnmodifiable(f.func.params);
      expectUnmodifiable(f.outer.methods.first.params);
      expectUnmodifiable(f.outer.initializers.first.params);
      expectUnmodifiable(f.myEnum.cases.first.params);
    });

    test('excludes unconditionally unavailable declarations, nested types, '
        'members, and extensions targeting unavailable compounds', () {
      final unavail = [
        internal.AvailabilityInfo(
          domain: '*',
          unavailable: true,
          introduced: null,
          deprecated: null,
          obsoleted: null,
        ),
      ];

      final availInUnavail = makeClass('AvailInUnavail');
      final unavailClass = makeClass(
        'UnavailClass',
        availability: unavail,
        nestedDeclarations: [availInUnavail],
      );
      availInUnavail.nestingParent = unavailClass;

      final unavailStruct = makeStruct('UnavailStruct', availability: unavail);
      final unavailEnum = makeEnum('UnavailEnum', availability: unavail);
      final unavailFunc = makeGlobalFunc('unavailFunc', availability: unavail);
      final unavailGlobal = makeGlobalVar(
        'unavailGlobal',
        availability: unavail,
      );

      final extOnUnavail = makeExtension(unavailClass);
      final extOnNestedInUnavail = makeExtension(availInUnavail);

      final unavailNested = makeClass('UnavailNested', availability: unavail);
      final extOnUnavailNested = makeExtension(unavailNested);
      final availNested = makeClass('AvailNested');

      final availClass = makeClass(
        'AvailClass',
        properties: [
          makeProp(
            'c:AvailClass:badProp',
            'badProp',
            internal.intType,
            availability: unavail,
          ),
          makeProp('c:AvailClass:goodProp', 'goodProp', internal.intType),
        ],
        methods: [
          makeMethod(
            'c:AvailClass:badMethod',
            'badMethod',
            internal.voidType,
            availability: unavail,
          ),
          makeMethod(
            'c:AvailClass:goodMethod',
            'goodMethod',
            internal.voidType,
          ),
        ],
        initializers: [
          makeInit('c:AvailClass:badInit', availability: unavail),
          makeInit('c:AvailClass:goodInit'),
        ],
        nestedDeclarations: [unavailNested, availNested],
      );
      unavailNested.nestingParent = availClass;
      availNested.nestingParent = availClass;

      final unavailExt = makeExtension(availClass, availability: unavail);
      final availExt = makeExtension(
        availClass,
        properties: [
          makeProp(
            'c:AvailClass:badExtProp',
            'badExtProp',
            internal.intType,
            availability: unavail,
            isExtensionMember: true,
          ),
          makeProp(
            'c:AvailClass:goodExtProp',
            'goodExtProp',
            internal.intType,
            isExtensionMember: true,
          ),
        ],
        methods: [
          makeMethod(
            'c:AvailClass:badExtMethod',
            'badExtMethod',
            internal.voidType,
            availability: unavail,
            isExtensionMember: true,
          ),
          makeMethod(
            'c:AvailClass:goodExtMethod',
            'goodExtMethod',
            internal.voidType,
            isExtensionMember: true,
          ),
        ],
        initializers: [
          makeInit(
            'c:AvailClass:badExtInit',
            availability: unavail,
            isExtensionMember: true,
          ),
          makeInit('c:AvailClass:goodExtInit', isExtensionMember: true),
        ],
      );

      final availEnum = makeEnum(
        'AvailEnum',
        cases: [
          makeEnumCase('e:AvailEnum:badCase', 'badCase', availability: unavail),
          makeEnumCase('e:AvailEnum:goodCase', 'goodCase'),
        ],
      );

      final roots = buildPublicAst([
        unavailClass,
        availInUnavail,
        unavailStruct,
        unavailEnum,
        unavailFunc,
        unavailGlobal,
        extOnUnavail,
        extOnNestedInUnavail,
        extOnUnavailNested,
        unavailNested,
        unavailExt,
        availClass,
        availExt,
        availEnum,
      ]);

      expect(roots, hasLength(3));
      final cls = roots.whereType<ClassDecl>().single;
      expect(cls.originalName, 'AvailClass');
      expect(cls.properties.map((p) => p.originalName), ['goodProp']);
      expect(cls.methods.map((m) => m.originalName), ['goodMethod']);
      expect(cls.initializers.map((i) => i.usr), ['c:AvailClass:goodInit']);
      expect(cls.nestedDeclarations.map((n) => n.originalName), [
        'AvailNested',
      ]);

      final ext = roots.whereType<Extension>().single;
      expect(ext.extendedType, same(cls));
      expect(ext.properties.map((p) => p.originalName), ['goodExtProp']);
      expect(ext.methods.map((m) => m.originalName), ['goodExtMethod']);
      expect(ext.initializers.map((i) => i.usr), ['c:AvailClass:goodExtInit']);

      final enm = roots.whereType<EnumClass>().single;
      expect(enm.originalName, 'AvailEnum');
      expect(enm.cases.map((c) => c.originalName), ['goodCase']);
    });
  });

  group('inclusion mutations', () {
    test('isIncluded and includeExtensions write through to internal AST', () {
      final f = _SampleFixture();

      f.outer.isIncluded = true;
      f.outer.includeExtensions = false;
      f.ext.isIncluded = true;
      f.func.isIncluded = true;
      f.global.isIncluded = true;
      f.outer.properties.single.isIncluded = false;
      f.outer.initializers.first.isIncluded = false;
      f.outer.methods.first.isIncluded = false;
      f.myEnum.cases.first.isIncluded = false;

      expect(f.outerClass.isIncluded, isTrue);
      expect(f.outerClass.includeExtensions, isFalse);
      expect(f.extDecl.isIncluded, isTrue);
      expect(f.funcDecl.isIncluded, isTrue);
      expect(f.globalDecl.isIncluded, isTrue);
      expect(f.prop.isIncluded, isFalse);
      expect(f.initDecl.isIncluded, isFalse);
      expect(f.method.isIncluded, isFalse);
      expect(f.enumCase.isIncluded, isFalse);
    });
  });

  group('Visitor', () {
    test('subclass and callback visitors traverse in identical order', () {
      final f = _SampleFixture();

      final recorder = _RecordingVisitor();
      recorder.visitAll(f.roots);
      expect(recorder.log, [
        'ClassDecl:Outer',
        'Property:prop',
        'Initializer:init',
        'Param:x',
        'Initializer:init',
        'Method:greet',
        'Param:to',
        'Method:+',
        'Param:lhs',
        'Param:rhs',
        'ClassDecl:Inner',
        'Extension:Outer',
        'Property:extProp',
        'Initializer:init',
        'Method:extFn',
        'EnumClass:MyEnum',
        'EnumCase:val',
        'Param:code',
        'EnumCase:raw',
        'Param:',
        'Func:doWork',
        'Param:n',
        'Global:version',
        'Struct:Point',
      ]);

      final callbackLog = <String>[];
      Visitor(
        classDecl: (n) => callbackLog.add('ClassDecl:${n.originalName}'),
        struct: (n) => callbackLog.add('Struct:${n.originalName}'),
        enumClass: (n) => callbackLog.add('EnumClass:${n.originalName}'),
        extension: (n) =>
            callbackLog.add('Extension:${n.extendedType.originalName}'),
        func: (n) => callbackLog.add('Func:${n.originalName}'),
        global: (n) => callbackLog.add('Global:${n.originalName}'),
        method: (n) => callbackLog.add('Method:${n.originalName}'),
        property: (n) => callbackLog.add('Property:${n.originalName}'),
        initializer: (n) => callbackLog.add('Initializer:${n.originalName}'),
        enumCase: (n) => callbackLog.add('EnumCase:${n.originalName}'),
        param: (n) => callbackLog.add('Param:${n.originalName}'),
      ).visitAll(f.roots);
      expect(callbackLog, recorder.log);
    });

    test('supports const factory Visitor', () {
      const emptyVisitor = Visitor();
      const compoundVisitor = Visitor(compound: _noopCompound);

      expect(identical(emptyVisitor, const Visitor()), isTrue);
      expect(
        identical(compoundVisitor, const Visitor(compound: _noopCompound)),
        isTrue,
      );

      final f = _SampleFixture();
      emptyVisitor.visitAll(f.roots);
      compoundVisitor.visitAll(f.roots);
    });

    test('subclass visitCompound handles all compound nodes and falls back '
        'strictly when specific methods are overridden', () {
      final f = _SampleFixture();

      final compoundOnly = _CompoundOnlyVisitor();
      compoundOnly.visitAll(f.roots);
      expect(compoundOnly.log, [
        'Compound:Outer',
        'Compound:Inner',
        'Compound:MyEnum',
        'Compound:Point',
      ]);

      final compoundAndStruct = _CompoundAndStructVisitor();
      compoundAndStruct.visitAll(f.roots);
      expect(compoundAndStruct.log, [
        'Compound:Outer',
        'Compound:Inner',
        'Compound:MyEnum',
        'Struct:Point',
      ]);
    });

    test('callback compound handles all compound nodes and falls back strictly '
        'without running both compound and specific callbacks', () {
      final f = _SampleFixture();

      final compoundOnlyLog = <String>[];
      Visitor(
        compound: (n) => compoundOnlyLog.add('Compound:${n.originalName}'),
      ).visitAll(f.roots);
      expect(compoundOnlyLog, [
        'Compound:Outer',
        'Compound:Inner',
        'Compound:MyEnum',
        'Compound:Point',
      ]);

      final compoundAndStructLog = <String>[];
      Visitor(
        compound: (n) => compoundAndStructLog.add('Compound:${n.originalName}'),
        struct: (n) => compoundAndStructLog.add('Struct:${n.originalName}'),
      ).visitAll(f.roots);
      expect(compoundAndStructLog, [
        'Compound:Outer',
        'Compound:Inner',
        'Compound:MyEnum',
        'Struct:Point',
      ]);

      final compoundAndClassLog = <String>[];
      Visitor(
        compound: (n) => compoundAndClassLog.add('Compound:${n.originalName}'),
        classDecl: (n) =>
            compoundAndClassLog.add('ClassDecl:${n.originalName}'),
      ).visitAll(f.roots);
      expect(compoundAndClassLog, [
        'ClassDecl:Outer',
        'ClassDecl:Inner',
        'Compound:MyEnum',
        'Compound:Point',
      ]);

      final compoundAndEnumLog = <String>[];
      Visitor(
        compound: (n) => compoundAndEnumLog.add('Compound:${n.originalName}'),
        enumClass: (n) => compoundAndEnumLog.add('EnumClass:${n.originalName}'),
      ).visitAll(f.roots);
      expect(compoundAndEnumLog, [
        'Compound:Outer',
        'Compound:Inner',
        'EnumClass:MyEnum',
        'Compound:Point',
      ]);
    });
  });
}
