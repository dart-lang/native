// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

// Tests for caseless namespace enums (issue #4028).

import 'package:logging/logging.dart';
import 'package:swift2objc/src/ast/ast.dart';
import 'package:swift2objc/src/config.dart';
import 'package:swift2objc/src/context.dart';
import 'package:swift2objc/src/generator/generator.dart';
import 'package:swift2objc/src/parser/json.dart';
import 'package:swift2objc/src/parser/parser.dart';
import 'package:swift2objc/src/transformer/prune_uninhabited.dart';
import 'package:swift2objc/src/transformer/transformer.dart';
import 'package:test/test.dart';

import '../utils.dart';
import 'ast_test_utils.dart';

void main() {
  final context = Context(Logger.root);

  group('caseless enum transformation', () {
    test(
      'omits wrappedInstance, wrapperInitializer, and instance members while '
      'preserving static members and nested declarations',
      () {
        final nestedClass = makeClass('NestedClass', isIncluded: true);
        final nestedStruct = makeStruct('NestedStruct', isIncluded: true);
        final nestedEnum = makeEnum(
          'NestedEnum',
          cases: [makeEnumCase('e:NestedEnum:a', 'a')],
          isIncluded: true,
        );

        final caselessEnum = makeEnum(
          'Namespace',
          properties: [
            makeProp(
              'e:Namespace:staticProp',
              'version',
              intType,
              isStatic: true,
            ),
            makeProp('e:Namespace:instProp', 'instProp', intType),
          ],
          methods: [
            makeMethod(
              'e:Namespace:staticFunc',
              'helper',
              intType,
              isStatic: true,
            ),
            makeMethod('e:Namespace:instFunc', 'instFunc', intType),
          ],
          initializers: [makeInit('e:Namespace:init')],
          nestedDeclarations: [nestedClass, nestedStruct, nestedEnum],
          isIncluded: true,
        );
        nestedClass.nestingParent = caselessEnum;
        nestedStruct.nestingParent = caselessEnum;
        nestedEnum.nestingParent = caselessEnum;

        final result = transform(context, [caselessEnum]);
        final wrapper = result.whereType<ClassDeclaration>().single;

        expect(wrapper.name, equals('NamespaceWrapper'));
        expect(wrapper.isStub, isFalse);
        expect(wrapper.wrappedInstance, isNull);
        expect(wrapper.wrapperInitializer, isNull);
        expect(wrapper.initializers, isEmpty);
        expect(wrapper.properties.map((p) => p.name), equals(['version']));
        expect(wrapper.methods.map((m) => m.name), equals(['helper']));
        expect(
          wrapper.nestedDeclarations.map((d) => d.name),
          unorderedEquals([
            'NestedClassWrapper',
            'NestedStructWrapper',
            'NestedEnumWrapper',
          ]),
        );

        final generated = generate(result);
        expect(generated, contains('public class NamespaceWrapper: NSObject'));
        expect(generated, isNot(contains('var wrappedInstance: Namespace\n')));
        expect(
          generated,
          isNot(contains('init(_ wrappedInstance: Namespace)')),
        );
        expect(generated, contains('static public var version'));
        expect(generated, contains('static public func helper'));
        expect(generated, isNot(contains('instProp')));
        expect(generated, isNot(contains('instFunc')));
      },
    );

    test(
      'stubbed caseless enum omits wrappedInstance and generates stub comment',
      () {
        final nestedClass = makeClass('NestedApi');
        final caselessOuter = makeEnum(
          'OuterNamespace',
          methods: [
            makeMethod(
              'e:OuterNamespace:staticFunc',
              'hiddenHelper',
              intType,
              isStatic: true,
            ),
          ],
          nestedDeclarations: [nestedClass],
        );
        nestedClass.nestingParent = caselessOuter;

        final result = transform(
          context,
          [caselessOuter],
          visitors: [
            includeByName({'NestedApi'}),
          ],
        );

        final outerWrapper = result.whereType<ClassDeclaration>().single;
        expect(outerWrapper.name, equals('OuterNamespaceWrapper'));
        expect(outerWrapper.isStub, isTrue);
        expect(outerWrapper.wrappedInstance, isNull);
        expect(outerWrapper.wrapperInitializer, isNull);
        expect(outerWrapper.methods, isEmpty);
        expect(outerWrapper.properties, isEmpty);
        expect(outerWrapper.initializers, isEmpty);

        final nestedWrapper =
            outerWrapper.nestedDeclarations.single as ClassDeclaration;
        expect(nestedWrapper.name, equals('NestedApiWrapper'));
        expect(nestedWrapper.isStub, isFalse);

        final generated = generate(result);
        expect(
          generated,
          contains(
            '// This wrapper is a stub. To generate the full wrapper, set\n'
            "// isIncluded = true for OuterNamespace in your config's visitors.",
          ),
        );
        expect(
          generated,
          isNot(contains('var wrappedInstance: OuterNamespace\n')),
        );
        expect(generated, contains('class NestedApiWrapper'));
      },
    );

    test('extension on caseless enum keeps static members, skips instance '
        'members, and drops instance-only extensions', () {
      final caselessEnum = makeEnum('CaselessNamespace', isIncluded: true);
      final instanceOnlyEnum = makeEnum(
        'InstanceOnlyNamespace',
        isIncluded: true,
      );

      final mixedExt = makeExtension(
        caselessEnum,
        properties: [
          makeProp(
            'e:CaselessNamespace:extStaticProp',
            'extStaticProp',
            intType,
            isStatic: true,
            isExtensionMember: true,
          ),
          makeProp(
            'e:CaselessNamespace:extInstProp',
            'extInstProp',
            intType,
            isExtensionMember: true,
          ),
        ],
        methods: [
          makeMethod(
            'e:CaselessNamespace:extStaticFunc',
            'extStaticFunc',
            intType,
            isStatic: true,
            isExtensionMember: true,
          ),
          makeMethod(
            'e:CaselessNamespace:extInstFunc',
            'extInstFunc',
            intType,
            isExtensionMember: true,
          ),
        ],
        initializers: [
          makeInit('e:CaselessNamespace:extInit', isExtensionMember: true),
        ],
        isIncluded: true,
      );

      final instanceOnlyExt = makeExtension(
        instanceOnlyEnum,
        properties: [
          makeProp(
            'e:InstanceOnlyNamespace:onlyInstProp',
            'onlyInstProp',
            intType,
            isExtensionMember: true,
          ),
        ],
        methods: [
          makeMethod(
            'e:InstanceOnlyNamespace:onlyInstFunc',
            'onlyInstFunc',
            intType,
            isExtensionMember: true,
          ),
        ],
        initializers: [
          makeInit(
            'e:InstanceOnlyNamespace:onlyInstInit',
            isExtensionMember: true,
          ),
        ],
        isIncluded: true,
      );

      final result = transform(context, [
        caselessEnum,
        instanceOnlyEnum,
        mixedExt,
        instanceOnlyExt,
      ]);

      final extensions = result.whereType<ExtensionDeclaration>().toList();
      expect(extensions, hasLength(1));

      final emittedExt = extensions.single;
      expect(
        emittedExt.extendedType.declaration.name,
        equals('CaselessNamespaceWrapper'),
      );
      expect(
        emittedExt.properties.map((p) => p.name),
        equals(['extStaticProp']),
      );
      expect(emittedExt.methods.map((m) => m.name), equals(['extStaticFunc']));
      expect(emittedExt.initializers, isEmpty);

      final generated = generate(result);
      expect(generated, contains('extension CaselessNamespaceWrapper'));
      expect(
        generated,
        isNot(contains('extension InstanceOnlyNamespaceWrapper')),
      );
      expect(generated, contains('extStaticProp'));
      expect(generated, contains('extStaticFunc'));
      expect(generated, isNot(contains('extInstProp')));
      expect(generated, isNot(contains('extInstFunc')));
      expect(generated, isNot(contains('onlyInstProp')));
      expect(generated, isNot(contains('onlyInstFunc')));
    });

    test(
      'inhabited enum with all cases filtered out retains wrappedInstance',
      () {
        final inhabitedEnum = makeEnum(
          'FilteredCasesEnum',
          cases: [
            makeEnumCase(
              'e:FilteredCasesEnum:hidden',
              'hidden',
              isIncluded: false,
            ),
          ],
          methods: [
            makeMethod('e:FilteredCasesEnum:instMethod', 'describe', intType),
          ],
          isIncluded: true,
        );

        final result = transform(context, [inhabitedEnum]);
        final wrapper = result.whereType<ClassDeclaration>().single;

        expect(wrapper.name, equals('FilteredCasesEnumWrapper'));
        expect(wrapper.wrappedInstance, isNotNull);
        expect(wrapper.wrapperInitializer, isNotNull);
        expect(wrapper.methods.map((m) => m.name), equals(['describe']));
      },
    );

    test('skips methods, properties, initializers, enum cases, and globals '
        'whose signatures reference a caseless enum', () {
      final caselessEnum = makeEnum('Namespace', isIncluded: true);
      final nsType = caselessEnum.asDeclaredType;
      final nsOpt = OptionalType(nsType);
      final nsInout = InoutType(nsType);
      final nsTuple = TupleType([
        TupleElement(type: intType),
        TupleElement(type: nsOpt),
      ]);
      final nsAlias = TypealiasDeclaration(
        id: 'ta:NamespaceAlias',
        name: 'NamespaceAlias',
        source: null,
        availability: const [],
        target: nsType,
      );
      final nsAliasType = nsAlias.asDeclaredType;
      const arrayDecl = BuiltInDeclaration(id: 's:Sa', name: 'Array');
      final nsArray = DeclaredType(
        id: arrayDecl.id,
        declaration: arrayDecl,
        typeParams: [nsType],
      );
      final nsOptArray = DeclaredType(
        id: arrayDecl.id,
        declaration: arrayDecl,
        typeParams: [nsOpt],
      );
      final intArray = DeclaredType(
        id: arrayDecl.id,
        declaration: arrayDecl,
        typeParams: [intType],
      );

      final consumerClass = makeClass(
        'Consumer',
        properties: [
          makeProp('c:Consumer:pDirect', 'pDirect', nsType),
          makeProp('c:Consumer:pOpt', 'pOpt', nsOpt, hasSetter: true),
          makeProp('c:Consumer:pTuple', 'pTuple', nsTuple),
          makeProp('c:Consumer:pAlias', 'pAlias', nsAliasType),
          makeProp('c:Consumer:pArray', 'pArray', nsArray),
          makeProp('c:Consumer:pOptArray', 'pOptArray', nsOptArray),
          makeProp('c:Consumer:pIntArray', 'pIntArray', intArray),
          makeProp('c:Consumer:pOk', 'pOk', intType),
        ],
        methods: [
          makeMethod(
            'c:Consumer:mDirectParam',
            'mDirectParam',
            voidType,
            params: [Parameter(name: 'x', type: nsType)],
          ),
          makeMethod(
            'c:Consumer:mOptParam',
            'mOptParam',
            voidType,
            params: [Parameter(name: 'x', type: nsOpt)],
          ),
          makeMethod('c:Consumer:mOptReturn', 'mOptReturn', nsOpt),
          makeMethod(
            'c:Consumer:mInout',
            'mInout',
            voidType,
            params: [Parameter(name: 'x', type: nsInout)],
          ),
          makeMethod(
            'c:Consumer:mTuple',
            'mTuple',
            voidType,
            params: [Parameter(name: 'x', type: nsTuple)],
          ),
          makeMethod(
            'c:Consumer:mAlias',
            'mAlias',
            nsAliasType,
            params: [Parameter(name: 'x', type: nsAliasType)],
          ),
          makeMethod(
            'c:Consumer:mArrayParam',
            'mArrayParam',
            voidType,
            params: [Parameter(name: 'x', type: nsArray)],
          ),
          makeMethod(
            'c:Consumer:mOptArrayReturn',
            'mOptArrayReturn',
            nsOptArray,
          ),
          makeMethod(
            'c:Consumer:mIntArray',
            'mIntArray',
            intArray,
            params: [Parameter(name: 'x', type: intArray)],
          ),
          makeMethod('c:Consumer:mOk', 'mOk', intType),
        ],
        initializers: [
          makeInit(
            'c:Consumer:initNs',
            params: [Parameter(name: 'x', type: nsOpt)],
          ),
          makeInit(
            'c:Consumer:initNsArray',
            params: [Parameter(name: 'x', type: nsArray)],
          ),
          makeInit('c:Consumer:initOk'),
        ],
        isIncluded: true,
      );

      final holderEnum = makeEnum(
        'HolderEnum',
        cases: [
          makeEnumCase(
            'e:HolderEnum:bad',
            'bad',
            params: [EnumCaseParam(name: '', type: nsOpt)],
          ),
          makeEnumCase(
            'e:HolderEnum:badArray',
            'badArray',
            params: [EnumCaseParam(name: '', type: nsArray)],
          ),
          makeEnumCase('e:HolderEnum:good', 'good'),
        ],
        isIncluded: true,
      );

      final badGlobalFunc = GlobalFunctionDeclaration(
        id: 'gf:takeNs',
        name: 'takeNs',
        source: null,
        availability: const [],
        params: [Parameter(name: 'x', type: nsOpt)],
        returnType: voidType,
        isIncluded: true,
      );
      final badArrayGlobalFunc = GlobalFunctionDeclaration(
        id: 'gf:takeNsArray',
        name: 'takeNsArray',
        source: null,
        availability: const [],
        params: [Parameter(name: 'x', type: nsArray)],
        returnType: voidType,
        isIncluded: true,
      );
      final badGlobalVar = makeGlobalVar(
        'nsVar',
        type: nsAliasType,
        isIncluded: true,
      );
      final badArrayGlobalVar = makeGlobalVar(
        'nsArrayVar',
        type: nsOptArray,
        isIncluded: true,
      );

      final result = transform(context, [
        caselessEnum,
        nsAlias,
        consumerClass,
        holderEnum,
        badGlobalFunc,
        badArrayGlobalFunc,
        badGlobalVar,
        badArrayGlobalVar,
      ]);

      final classes = result.whereType<ClassDeclaration>().toList();
      expect(classes.any((c) => c.name == 'GlobalsWrapper'), isFalse);

      final consumerWrapper = classes.singleWhere(
        (c) => c.name == 'ConsumerWrapper',
      );
      expect(
        consumerWrapper.properties.map((p) => p.name),
        equals(['pIntArray', 'pOk']),
      );
      expect(
        consumerWrapper.methods.map((m) => m.name),
        equals(['mIntArray', 'mOk']),
      );
      expect(consumerWrapper.initializers, hasLength(1));
      expect(consumerWrapper.initializers.single.params, isEmpty);

      final holderWrapper = classes.singleWhere(
        (c) => c.name == 'HolderEnumWrapper',
      );
      expect(holderWrapper.properties.map((p) => p.name), equals(['good']));
      expect(holderWrapper.methods, isEmpty);
    });

    test('containsUninhabitedType covers all ReferredType variants', () {
      final caselessEnum = makeEnum('Empty');
      final inhabitedEnum = makeEnum(
        'NonEmpty',
        cases: [makeEnumCase('e:NonEmpty:a', 'a')],
      );
      final caselessType = caselessEnum.asDeclaredType;
      final inhabitedType = inhabitedEnum.asDeclaredType;
      const arrayDecl = BuiltInDeclaration(id: 's:Sa', name: 'Array');
      final aliasToCaseless = TypealiasDeclaration(
        id: 'ta:EmptyAlias',
        name: 'EmptyAlias',
        source: null,
        availability: const [],
        target: caselessType,
      ).asDeclaredType;
      final aliasToInhabited = TypealiasDeclaration(
        id: 'ta:IntAlias',
        name: 'IntAlias',
        source: null,
        availability: const [],
        target: intType,
      ).asDeclaredType;

      expect(containsUninhabitedType(caselessType), isTrue);
      expect(containsUninhabitedType(inhabitedType), isFalse);
      expect(containsUninhabitedType(intType), isFalse);
      expect(containsUninhabitedType(aliasToCaseless), isTrue);
      expect(containsUninhabitedType(aliasToInhabited), isFalse);
      expect(
        containsUninhabitedType(
          DeclaredType(
            id: arrayDecl.id,
            declaration: arrayDecl,
            typeParams: [caselessType],
          ),
        ),
        isTrue,
      );
      expect(
        containsUninhabitedType(
          DeclaredType(
            id: arrayDecl.id,
            declaration: arrayDecl,
            typeParams: [OptionalType(caselessType)],
          ),
        ),
        isTrue,
      );
      expect(
        containsUninhabitedType(
          DeclaredType(
            id: arrayDecl.id,
            declaration: arrayDecl,
            typeParams: [intType],
          ),
        ),
        isFalse,
      );
      expect(containsUninhabitedType(OptionalType(caselessType)), isTrue);
      expect(containsUninhabitedType(OptionalType(intType)), isFalse);
      expect(containsUninhabitedType(InoutType(caselessType)), isTrue);
      expect(containsUninhabitedType(InoutType(intType)), isFalse);
      expect(
        containsUninhabitedType(
          TupleType([
            TupleElement(type: intType),
            TupleElement(type: caselessType),
          ]),
        ),
        isTrue,
      );
      expect(
        containsUninhabitedType(
          TupleType([
            TupleElement(type: intType),
            TupleElement(type: inhabitedType),
          ]),
        ),
        isFalse,
      );
      expect(
        containsUninhabitedType(const GenericType(id: 'g:T', name: 'T')),
        isFalse,
      );
    });

    test('EnumDeclaration asserts hasCases || cases.isEmpty', () {
      expect(
        () => EnumDeclaration(
          id: 'e:Invalid',
          name: 'Invalid',
          source: null,
          availability: const [],
          cases: [makeEnumCase('e:Invalid:a', 'a')],
          hasCases: false,
          properties: const [],
          methods: const [],
          initializers: const [],
        ),
        throwsA(isA<AssertionError>()),
      );
    });

    test('pruned uninhabited members, globals, caseless instance members, and '
        'instance-only extensions do not pull in orphan stub wrappers', () {
      final memberDep = makeClass('MemberDep');
      final initDep = makeClass('InitDep');
      final caseDep = makeClass('CaseDep');
      final globalFuncDep = makeClass('GlobalFuncDep');
      final globalVarDep = makeClass('GlobalVarDep');
      final caselessInstDep = makeClass('CaselessInstDep');
      final extInstDep = makeClass('ExtInstDep');
      final excludedCaseless = makeEnum('ExcludedCaseless');

      final caseless = makeEnum(
        'Namespace',
        properties: [
          makeProp(
            'e:Namespace:instP',
            'instP',
            caselessInstDep.asDeclaredType,
          ),
        ],
        methods: [
          makeMethod(
            'e:Namespace:instM',
            'instM',
            caselessInstDep.asDeclaredType,
          ),
          makeMethod(
            'e:Namespace:eq',
            '==',
            boolType,
            params: [
              Parameter(name: 'lhs', type: caselessInstDep.asDeclaredType),
              Parameter(name: 'rhs', type: caselessInstDep.asDeclaredType),
            ],
            isStatic: true,
            isOperator: true,
          ),
        ],
        initializers: [
          makeInit(
            'e:Namespace:init',
            params: [
              Parameter(name: 'd', type: caselessInstDep.asDeclaredType),
            ],
          ),
        ],
        isIncluded: true,
      );
      final nsType = caseless.asDeclaredType;

      final host = makeClass(
        'Host',
        properties: [
          makeProp(
            'c:Host:badTupleProp',
            'badTupleProp',
            TupleType([
              TupleElement(type: nsType),
              TupleElement(type: memberDep.asDeclaredType),
            ]),
          ),
        ],
        methods: [
          makeMethod(
            'c:Host:badMethod',
            'badMethod',
            memberDep.asDeclaredType,
            params: [Parameter(name: 'ns', type: nsType)],
          ),
        ],
        initializers: [
          makeInit(
            'c:Host:badInit',
            params: [
              Parameter(name: 'ns', type: nsType),
              Parameter(name: 'd', type: initDep.asDeclaredType),
            ],
          ),
        ],
        isIncluded: true,
      );

      final holderEnum = makeEnum(
        'HolderEnum',
        cases: [
          makeEnumCase('e:HolderEnum:ok', 'ok'),
          makeEnumCase(
            'e:HolderEnum:bad',
            'bad',
            params: [
              EnumCaseParam(name: 'ns', type: nsType),
              EnumCaseParam(name: 'd', type: caseDep.asDeclaredType),
            ],
          ),
        ],
        isIncluded: true,
      );

      final badGlobalFunc = GlobalFunctionDeclaration(
        id: 'gf:badGlobal',
        name: 'badGlobal',
        source: null,
        availability: const [],
        params: [Parameter(name: 'ns', type: nsType)],
        returnType: globalFuncDep.asDeclaredType,
        isIncluded: true,
      );
      final badGlobalVar = makeGlobalVar(
        'badGlobalVar',
        type: TupleType([
          TupleElement(type: nsType),
          TupleElement(type: globalVarDep.asDeclaredType),
        ]),
        isIncluded: true,
      );

      final caselessInstOnlyExt = makeExtension(
        excludedCaseless,
        methods: [
          makeMethod(
            'e:ExcludedCaseless:instExt',
            'instExt',
            extInstDep.asDeclaredType,
            isExtensionMember: true,
          ),
        ],
        isIncluded: true,
      );

      final result = transform(context, [
        caseless,
        excludedCaseless,
        caselessInstOnlyExt,
        host,
        holderEnum,
        badGlobalFunc,
        badGlobalVar,
        memberDep,
        initDep,
        caseDep,
        globalFuncDep,
        globalVarDep,
        caselessInstDep,
        extInstDep,
      ]);

      expect(result.whereType<ExtensionDeclaration>(), isEmpty);
      expect(
        result.whereType<ClassDeclaration>().map((c) => c.name),
        unorderedEquals([
          'NamespaceWrapper',
          'HostWrapper',
          'HolderEnumWrapper',
        ]),
      );
    });

    test(
      'pruned uninhabited overload does not shadow valid overload in dedupe',
      () {
        final caseless = makeEnum('Namespace', isIncluded: true);
        final host = makeClass(
          'OverloadHost',
          methods: [
            makeMethod(
              'c:OverloadHost:foo1',
              'foo',
              voidType,
              params: [Parameter(name: '_', type: caseless.asDeclaredType)],
            ),
            makeMethod(
              'c:OverloadHost:foo2',
              'foo',
              intType,
              params: [Parameter(name: '_', type: intType)],
            ),
          ],
          initializers: [
            makeInit(
              'c:OverloadHost:init1',
              params: [Parameter(name: '_', type: caseless.asDeclaredType)],
            ),
            makeInit(
              'c:OverloadHost:init2',
              params: [Parameter(name: '_', type: intType)],
            ),
          ],
          isIncluded: true,
        );

        final result = transform(context, [caseless, host]);
        final hostWrapper = result.whereType<ClassDeclaration>().singleWhere(
          (c) => c.name == 'OverloadHostWrapper',
        );

        expect(hostWrapper.methods.map((m) => m.name), equals(['foo']));
        expect(hostWrapper.methods.single.returnType.sameAs(intType), isTrue);
        expect(hostWrapper.initializers, hasLength(1));
        expect(
          hostWrapper.initializers.single.params.single.type.sameAs(intType),
          isTrue,
        );
      },
    );

    test('struct with uninhabited stored property does not synthesize invalid '
        'partial memberwise initializer', () {
      final caseless = makeEnum('Namespace', isIncluded: true);
      final struct = makeStruct(
        'HasUninhabitedField',
        properties: [
          makeProp(
            's:HasUninhabitedField:ns',
            'ns',
            OptionalType(caseless.asDeclaredType),
            hasExplicitGetter: false,
          ),
          makeProp(
            's:HasUninhabitedField:x',
            'x',
            intType,
            hasExplicitGetter: false,
          ),
        ],
        isIncluded: true,
      );

      final result = transform(context, [caseless, struct]);
      final structWrapper = result.whereType<ClassDeclaration>().singleWhere(
        (c) => c.name == 'HasUninhabitedFieldWrapper',
      );

      expect(structWrapper.properties.map((p) => p.name), equals(['x']));
      expect(structWrapper.initializers, isEmpty);
    });

    test('pruned global declarations do not consume UniqueNamer names', () {
      final caseless = makeEnum('Namespace', isIncluded: true);
      final prunedGlobal = GlobalFunctionDeclaration(
        id: 'gf:helper',
        name: 'helper',
        source: null,
        availability: const [],
        params: [Parameter(name: 'x', type: caseless.asDeclaredType)],
        returnType: voidType,
        isIncluded: true,
      );
      final keptGlobal = makeGlobalVar('helper', isIncluded: true);
      final prunedCollidingGlobal = makeGlobalVar(
        'TargetWrapper',
        type: OptionalType(caseless.asDeclaredType),
        isIncluded: true,
      );
      final targetClass = makeClass('Target', isIncluded: true);

      final result = transform(context, [
        caseless,
        prunedGlobal,
        keptGlobal,
        prunedCollidingGlobal,
        targetClass,
      ]);

      final classes = result.whereType<ClassDeclaration>().toList();
      expect(
        classes.map((c) => c.name),
        unorderedEquals([
          'NamespaceWrapper',
          'TargetWrapper',
          'GlobalsWrapper',
        ]),
      );
      final globalsWrapper = classes.singleWhere(
        (c) => c.name == 'GlobalsWrapper',
      );
      expect(
        globalsWrapper.properties.map((p) => p.name),
        equals(['helperWrapper']),
      );
      expect(globalsWrapper.methods, isEmpty);
    });

    test('visitors setting isIncluded = true on uninhabited top-level globals '
        'still prunes them', () {
      final caseless = makeEnum('Namespace');
      final badGlobalFunc = GlobalFunctionDeclaration(
        id: 'gf:takeNs',
        name: 'takeNs',
        source: null,
        availability: const [],
        params: [Parameter(name: 'x', type: caseless.asDeclaredType)],
        returnType: voidType,
      );
      final badGlobalVar = makeGlobalVar(
        'nsVar',
        type: OptionalType(caseless.asDeclaredType),
      );
      final okGlobalVar = makeGlobalVar('okVar');

      final result = transform(
        context,
        [caseless, badGlobalFunc, badGlobalVar, okGlobalVar],
        visitors: [includeAll],
      );

      final globalsWrapper = result.whereType<ClassDeclaration>().singleWhere(
        (c) => c.name == 'GlobalsWrapper',
      );
      expect(globalsWrapper.methods, isEmpty);
      expect(
        globalsWrapper.properties.map((p) => p.name),
        equals(['okVarWrapper']),
      );
    });
  });

  group('raw symbolgraph hasCases parsing', () {
    List<Declaration> parseRawSymbolgraph({
      required List<Map<String, Object?>> symbols,
      required List<Map<String, Object?>> relationships,
    }) {
      final inputConfig = JsonFileInputConfig(
        jsonFile: Uri.file('test.symbols.json'),
      );
      final symbolgraph = ParsedSymbolgraph()
        ..merge(
          parseSymbolgraph(
            inputConfig,
            Json({
              'module': {'name': 'TestModule'},
              'symbols': symbols,
              'relationships': relationships,
            }),
          ),
        );
      return parseDeclarations(context, symbolgraph);
    }

    Map<String, Object?> enumJson(String id, String name) => {
      'kind': {'identifier': 'swift.enum'},
      'identifier': {'precise': id},
      'declarationFragments': [
        {'kind': 'keyword', 'spelling': 'enum'},
        {'kind': 'text', 'spelling': ' '},
        {'kind': 'identifier', 'spelling': name},
      ],
    };

    Map<String, Object?> memberOf(String source, String target) => {
      'kind': 'memberOf',
      'source': source,
      'target': target,
    };

    test('sets hasCases true when enum only has unparsed closure case or '
        'obsoleted case', () {
      final decls = parseRawSymbolgraph(
        symbols: [
          enumJson('e:ClosureCaseEnum', 'ClosureCaseEnum'),
          {
            'kind': {'identifier': 'swift.enum.case'},
            'identifier': {'precise': 'e:ClosureCaseEnum:cb'},
            'declarationFragments': [
              {'kind': 'keyword', 'spelling': 'case'},
              {'kind': 'text', 'spelling': ' '},
              {'kind': 'identifier', 'spelling': 'cb'},
              {'kind': 'text', 'spelling': '(() -> '},
              {
                'kind': 'typeIdentifier',
                'spelling': 'Void',
                'preciseIdentifier': 's:s4Voida',
              },
              {'kind': 'text', 'spelling': ')'},
            ],
          },
          enumJson('e:ObsoletedCaseEnum', 'ObsoletedCaseEnum'),
          {
            'kind': {'identifier': 'swift.enum.case'},
            'identifier': {'precise': 'e:ObsoletedCaseEnum:old'},
            'availability': [
              {
                'domain': 'Swift',
                'obsoleted': {'major': 1},
              },
            ],
            'declarationFragments': [
              {'kind': 'keyword', 'spelling': 'case'},
              {'kind': 'text', 'spelling': ' '},
              {'kind': 'identifier', 'spelling': 'old'},
            ],
          },
        ],
        relationships: [
          memberOf('e:ClosureCaseEnum:cb', 'e:ClosureCaseEnum'),
          memberOf('e:ObsoletedCaseEnum:old', 'e:ObsoletedCaseEnum'),
        ],
      );

      final closureEnum = decls.whereType<EnumDeclaration>().singleWhere(
        (e) => e.name == 'ClosureCaseEnum',
      );
      expect(closureEnum.cases, isEmpty);
      expect(closureEnum.hasCases, isTrue);

      final obsoletedEnum = decls.whereType<EnumDeclaration>().singleWhere(
        (e) => e.name == 'ObsoletedCaseEnum',
      );
      expect(obsoletedEnum.cases, isEmpty);
      expect(obsoletedEnum.hasCases, isTrue);
    });

    test('nested caseless enum inside inhabited enum and nested inhabited enum '
        'inside caseless enum respect relation targetId', () {
      final decls = parseRawSymbolgraph(
        symbols: [
          enumJson('e:OuterWithCase', 'OuterWithCase'),
          {
            'kind': {'identifier': 'swift.enum.case'},
            'identifier': {'precise': 'e:OuterWithCase:a'},
            'declarationFragments': [
              {'kind': 'keyword', 'spelling': 'case'},
              {'kind': 'text', 'spelling': ' '},
              {'kind': 'identifier', 'spelling': 'a'},
            ],
          },
          enumJson('e:OuterWithCase:InnerCaseless', 'InnerCaseless'),
          enumJson('e:OuterCaseless', 'OuterCaseless'),
          enumJson('e:OuterCaseless:InnerWithCase', 'InnerWithCase'),
          {
            'kind': {'identifier': 'swift.enum.case'},
            'identifier': {'precise': 'e:OuterCaseless:InnerWithCase:b'},
            'declarationFragments': [
              {'kind': 'keyword', 'spelling': 'case'},
              {'kind': 'text', 'spelling': ' '},
              {'kind': 'identifier', 'spelling': 'b'},
            ],
          },
        ],
        relationships: [
          memberOf('e:OuterWithCase:a', 'e:OuterWithCase'),
          memberOf('e:OuterWithCase:InnerCaseless', 'e:OuterWithCase'),
          memberOf('e:OuterCaseless:InnerWithCase', 'e:OuterCaseless'),
          memberOf(
            'e:OuterCaseless:InnerWithCase:b',
            'e:OuterCaseless:InnerWithCase',
          ),
        ],
      );

      final outerWithCase = decls.whereType<EnumDeclaration>().singleWhere(
        (e) => e.name == 'OuterWithCase',
      );
      final innerCaseless =
          outerWithCase.nestedDeclarations.single as EnumDeclaration;
      expect(outerWithCase.hasCases, isTrue);
      expect(outerWithCase.cases.map((c) => c.name), equals(['a']));
      expect(innerCaseless.name, equals('InnerCaseless'));
      expect(innerCaseless.hasCases, isFalse);
      expect(innerCaseless.cases, isEmpty);

      final outerCaseless = decls.whereType<EnumDeclaration>().singleWhere(
        (e) => e.name == 'OuterCaseless',
      );
      final innerWithCase =
          outerCaseless.nestedDeclarations.single as EnumDeclaration;
      expect(outerCaseless.hasCases, isFalse);
      expect(outerCaseless.cases, isEmpty);
      expect(innerWithCase.name, equals('InnerWithCase'));
      expect(innerWithCase.hasCases, isTrue);
      expect(innerWithCase.cases.map((c) => c.name), equals(['b']));
    });

    test('malformed sibling member symbols do not crash enum parsing', () {
      final decls = parseRawSymbolgraph(
        symbols: [
          enumJson('e:CaselessWithBadMembers', 'CaselessWithBadMembers'),
          {
            'identifier': {'precise': 'e:CaselessWithBadMembers:missingKind'},
          },
          {
            'kind': 'not-a-map',
            'identifier': {'precise': 'e:CaselessWithBadMembers:nonMapKind'},
          },
          {
            'kind': {'identifier': 42},
            'identifier': {'precise': 'e:CaselessWithBadMembers:nonStringId'},
          },
          enumJson('e:InhabitedWithBadMember', 'InhabitedWithBadMember'),
          {
            'kind': 'not-a-map',
            'identifier': {'precise': 'e:InhabitedWithBadMember:badSibling'},
          },
          {
            'kind': {'identifier': 'swift.enum.case'},
            'identifier': {'precise': 'e:InhabitedWithBadMember:ok'},
            'declarationFragments': [
              {'kind': 'keyword', 'spelling': 'case'},
              {'kind': 'text', 'spelling': ' '},
              {'kind': 'identifier', 'spelling': 'ok'},
            ],
          },
        ],
        relationships: [
          memberOf(
            'e:CaselessWithBadMembers:missingKind',
            'e:CaselessWithBadMembers',
          ),
          memberOf(
            'e:CaselessWithBadMembers:nonMapKind',
            'e:CaselessWithBadMembers',
          ),
          memberOf(
            'e:CaselessWithBadMembers:nonStringId',
            'e:CaselessWithBadMembers',
          ),
          memberOf(
            'e:InhabitedWithBadMember:badSibling',
            'e:InhabitedWithBadMember',
          ),
          memberOf('e:InhabitedWithBadMember:ok', 'e:InhabitedWithBadMember'),
        ],
      );

      final caseless = decls.whereType<EnumDeclaration>().singleWhere(
        (e) => e.name == 'CaselessWithBadMembers',
      );
      expect(caseless.hasCases, isFalse);
      expect(caseless.cases, isEmpty);

      final inhabited = decls.whereType<EnumDeclaration>().singleWhere(
        (e) => e.name == 'InhabitedWithBadMember',
      );
      expect(inhabited.hasCases, isTrue);
      expect(inhabited.cases.map((c) => c.name), equals(['ok']));
    });
  });
}
