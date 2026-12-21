// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

// Tests for caseless namespace enums (issue #4028).

import 'package:logging/logging.dart';
import 'package:swift2objc/src/ast/ast.dart';
import 'package:swift2objc/src/context.dart';
import 'package:swift2objc/src/generator/generator.dart';
import 'package:swift2objc/src/transformer/transformer.dart';
import 'package:swift2objc/src/transformer/utils.dart';
import 'package:test/test.dart';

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

        final result = transform(context, [
          caselessOuter,
        ], filter: (d) => d.name == 'NestedApi');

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
            '// This wrapper is a stub. To generate the full wrapper, '
            'add OuterNamespace',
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
  });
}
