// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:convert';
import 'dart:io';

import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:swift2objc/src/ast/ast.dart' hide Visitor;
import 'package:swift2objc/src/context.dart';
import 'package:swift2objc/src/parser/json.dart';
import 'package:swift2objc/src/parser/parser.dart';
import 'package:swift2objc/src/transformer/transformer.dart';
import 'package:swift2objc/swift2objc.dart';
import 'package:test/test.dart';

import '../utils.dart';

final _unconditionallyUnavailable = AvailabilityInfo(
  domain: '*',
  unavailable: true,
  introduced: null,
  deprecated: null,
  obsoleted: null,
);

final _iosUnavailable = AvailabilityInfo(
  domain: 'iOS',
  unavailable: true,
  introduced: null,
  deprecated: null,
  obsoleted: null,
);

final _wildcardDeprecated = AvailabilityInfo(
  domain: '*',
  unavailable: false,
  introduced: null,
  deprecated: AvailabilityVersion(major: 1, minor: 0, patch: null),
  obsoleted: null,
);

ClassDeclaration _makeClass(
  String name, {
  List<AvailabilityInfo> availability = const [],
  List<PropertyDeclaration> properties = const [],
  List<MethodDeclaration> methods = const [],
  List<InitializerDeclaration> initializers = const [],
  List<InnerNestableDeclaration> nestedDeclarations = const [],
  bool isIncluded = false,
}) => ClassDeclaration(
  id: 'c:$name',
  name: name,
  source: null,
  availability: availability,
  properties: properties,
  methods: methods,
  initializers: initializers,
  nestedDeclarations: nestedDeclarations,
  isIncluded: isIncluded,
);

StructDeclaration _makeStruct(
  String name, {
  List<AvailabilityInfo> availability = const [],
  List<PropertyDeclaration> properties = const [],
  List<InitializerDeclaration> initializers = const [],
}) => StructDeclaration(
  id: 's:$name',
  name: name,
  source: null,
  availability: availability,
  properties: properties,
  initializers: initializers,
);

EnumDeclaration _makeEnum(
  String name, {
  List<AvailabilityInfo> availability = const [],
  List<EnumCaseDeclaration> cases = const [],
  List<PropertyDeclaration> properties = const [],
  List<MethodDeclaration> methods = const [],
  List<InnerNestableDeclaration> nestedDeclarations = const [],
}) => EnumDeclaration(
  id: 'e:$name',
  name: name,
  source: null,
  availability: availability,
  cases: cases,
  hasCases: cases.isNotEmpty,
  properties: properties,
  methods: methods,
  initializers: [],
  nestedDeclarations: nestedDeclarations,
);

EnumCaseDeclaration _makeEnumCase(
  String id,
  String name, {
  List<AvailabilityInfo> availability = const [],
  List<EnumCaseParam> params = const [],
}) => EnumCaseDeclaration(
  id: id,
  name: name,
  source: null,
  availability: availability,
  params: params,
);

PropertyDeclaration _makeProp(
  String id,
  String name,
  ReferredType type, {
  List<AvailabilityInfo> availability = const [],
  bool hasExplicitGetter = true,
  bool isExtensionMember = false,
}) => PropertyDeclaration(
  id: id,
  name: name,
  source: null,
  availability: availability,
  type: type,
  hasSetter: !hasExplicitGetter,
  hasExplicitGetter: hasExplicitGetter,
  isExtensionMember: isExtensionMember,
);

MethodDeclaration _makeMethod(
  String id,
  String name,
  ReferredType returnType, {
  List<AvailabilityInfo> availability = const [],
  List<Parameter> params = const [],
  bool isExtensionMember = false,
  bool isIncluded = true,
}) => MethodDeclaration(
  id: id,
  name: name,
  source: null,
  availability: availability,
  returnType: returnType,
  params: params,
  isExtensionMember: isExtensionMember,
  isIncluded: isIncluded,
);

InitializerDeclaration _makeInit(
  String id, {
  List<AvailabilityInfo> availability = const [],
  List<Parameter> params = const [],
  bool isExtensionMember = false,
  bool isIncluded = true,
}) => InitializerDeclaration(
  id: id,
  source: null,
  availability: availability,
  params: params,
  hasObjCAnnotation: false,
  isOverriding: false,
  throws: false,
  async: false,
  isFailable: false,
  isExtensionMember: isExtensionMember,
  isIncluded: isIncluded,
);

ExtensionDeclaration _makeExtension(
  Declaration target, {
  List<AvailabilityInfo> availability = const [],
  List<MethodDeclaration> methods = const [],
  List<PropertyDeclaration> properties = const [],
  List<InitializerDeclaration> initializers = const [],
  bool isIncluded = false,
}) => ExtensionDeclaration(
  id: '${target.id}:ext',
  name: target.name,
  source: null,
  availability: availability,
  extendedType: target.asDeclaredType,
  methods: methods,
  properties: properties,
  initializers: initializers,
  isIncluded: isIncluded,
);

Map<String, Object?> _typeFragment(String name, String preciseId) => {
  'kind': 'typeIdentifier',
  'spelling': name,
  'preciseIdentifier': preciseId,
};

Map<String, Object?> _memberOfRelation(String sourceId, String targetId) => {
  'kind': 'memberOf',
  'source': sourceId,
  'target': targetId,
};

Map<String, Object?> _compoundSymbolJson({
  required String kind,
  required String keyword,
  required String id,
  required String name,
}) => {
  'kind': {'identifier': kind},
  'identifier': {'precise': id},
  'declarationFragments': [
    {'kind': 'keyword', 'spelling': keyword},
    {'kind': 'text', 'spelling': ' '},
    {'kind': 'identifier', 'spelling': name},
  ],
};

Map<String, Object?> _methodSymbolJson({
  required String id,
  required String name,
  required String paramName,
  required String paramType,
  required String paramTypeId,
  bool unavailable = false,
}) => {
  'kind': {'identifier': 'swift.method'},
  'identifier': {'precise': id},
  'declarationFragments': [
    {'kind': 'keyword', 'spelling': 'func'},
    {'kind': 'text', 'spelling': ' '},
    {'kind': 'identifier', 'spelling': name},
    {'kind': 'text', 'spelling': '('},
    {'kind': 'externalParam', 'spelling': paramName},
    {'kind': 'text', 'spelling': ': '},
    _typeFragment(paramType, paramTypeId),
    {'kind': 'text', 'spelling': ') -> '},
    _typeFragment('Int', 's:Si'),
  ],
  'functionSignature': {
    'returns': [_typeFragment('Int', 's:Si')],
  },
  if (unavailable)
    'availability': [
      {'domain': '*', 'isUnconditionallyUnavailable': true},
    ],
};

Map<String, Object?> _initSymbolJson({
  required String id,
  required String paramName,
  required String paramType,
  required String paramTypeId,
  bool unavailable = false,
}) => {
  'kind': {'identifier': 'swift.init'},
  'identifier': {'precise': id},
  'declarationFragments': [
    {'kind': 'keyword', 'spelling': 'init'},
    {'kind': 'text', 'spelling': '('},
    {'kind': 'externalParam', 'spelling': paramName},
    {'kind': 'text', 'spelling': ': '},
    _typeFragment(paramType, paramTypeId),
    {'kind': 'text', 'spelling': ')'},
  ],
  if (unavailable)
    'availability': [
      {'domain': '*', 'isUnconditionallyUnavailable': true},
    ],
};

Map<String, Object?> _storedPropertySymbolJson({
  required String id,
  required String name,
  required String typeName,
  required String typeId,
}) {
  final fragments = [
    {'kind': 'keyword', 'spelling': 'var'},
    {'kind': 'text', 'spelling': ' '},
    {'kind': 'identifier', 'spelling': name},
    {'kind': 'text', 'spelling': ': '},
    _typeFragment(typeName, typeId),
  ];
  return {
    'kind': {'identifier': 'swift.property'},
    'identifier': {'precise': id},
    'declarationFragments': fragments,
    'names': {'subHeading': fragments},
  };
}

List<Declaration> _parseAndTransformSymbolgraph(
  Context context, {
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
  final declarations = parseDeclarations(context, symbolgraph);
  return transform(context, declarations, visitors: [includeAll]);
}

void main() {
  final context = Context(Logger.root);

  group('AvailabilityInfo.isUnconditionallyUnavailable', () {
    test('returns true only when same entry has domain * and unavailable', () {
      expect(_unconditionallyUnavailable.isUnconditionallyUnavailable, isTrue);
      expect(_iosUnavailable.isUnconditionallyUnavailable, isFalse);
      expect(_wildcardDeprecated.isUnconditionallyUnavailable, isFalse);

      final mixedClass = _makeClass(
        'Mixed',
        availability: [_wildcardDeprecated, _iosUnavailable],
      );
      expect(mixedClass.isUnconditionallyUnavailable, isFalse);
    });
  });

  group('unconditionally unavailable filtering', () {
    test(
      'drops unavailable top-level declarations and their transitive deps',
      () {
        final depFromClass = _makeClass('DepFromClass');
        final depFromStruct = _makeClass('DepFromStruct');
        final depFromEnum = _makeClass('DepFromEnum');
        final depFromFunc = _makeClass('DepFromFunc');
        final depFromVar = _makeClass('DepFromVar');
        final depFromExt = _makeClass('DepFromExt');

        final availableClass = _makeClass('AvailableClass');
        final unavailClass = _makeClass(
          'UnavailClass',
          availability: [_unconditionallyUnavailable],
          methods: [
            _makeMethod('c:UnavailClass:m', 'm', depFromClass.asDeclaredType),
          ],
        );
        final unavailStruct = _makeStruct(
          'UnavailStruct',
          availability: [_unconditionallyUnavailable],
          properties: [
            _makeProp('s:UnavailStruct:p', 'p', depFromStruct.asDeclaredType),
          ],
        );
        final unavailEnum = _makeEnum(
          'UnavailEnum',
          availability: [_unconditionallyUnavailable],
          cases: [
            _makeEnumCase(
              'e:UnavailEnum:c',
              'c',
              params: [
                EnumCaseParam(name: 'v', type: depFromEnum.asDeclaredType),
              ],
            ),
          ],
        );
        final unavailFunc = GlobalFunctionDeclaration(
          id: 'f:unavailFunc',
          name: 'unavailFunc',
          source: null,
          availability: [_unconditionallyUnavailable],
          params: [],
          returnType: depFromFunc.asDeclaredType,
        );
        final unavailVar = GlobalVariableDeclaration(
          id: 'v:unavailVar',
          name: 'unavailVar',
          source: null,
          availability: [_unconditionallyUnavailable],
          type: depFromVar.asDeclaredType,
          isConstant: true,
          throws: false,
          async: false,
        );
        final unavailExt = _makeExtension(
          availableClass,
          availability: [_unconditionallyUnavailable],
          methods: [
            _makeMethod(
              'c:AvailableClass:extM',
              'extM',
              depFromExt.asDeclaredType,
              isExtensionMember: true,
            ),
          ],
        );

        final result = transform(
          context,
          [
            availableClass,
            unavailClass,
            unavailStruct,
            unavailEnum,
            unavailFunc,
            unavailVar,
            unavailExt,
            depFromClass,
            depFromStruct,
            depFromEnum,
            depFromFunc,
            depFromVar,
            depFromExt,
          ],
          visitors: [includeWhere((name) => !name.startsWith('DepFrom'))],
        );

        expect(result.whereType<ExtensionDeclaration>(), isEmpty);
        expect(
          result.whereType<ClassDeclaration>().map((c) => c.name),
          equals(['AvailableClassWrapper']),
        );
      },
    );

    test(
      'prunes unavailable members and nested types without pulling in deps',
      () {
        final methodDep = _makeClass('MethodDep');
        final propDep = _makeClass('PropDep');
        final initDep = _makeClass('InitDep');
        final caseDep = _makeClass('CaseDep');
        final nestedDep = _makeClass('NestedDep');
        final extMethodParamDep = _makeClass('ExtMethodParamDep');
        final extMethodReturnDep = _makeClass('ExtMethodReturnDep');
        final extPropDep = _makeClass('ExtPropDep');
        final extInitDep = _makeClass('ExtInitDep');

        final unavailNested = _makeClass(
          'UnavailNested',
          availability: [_unconditionallyUnavailable],
          methods: [
            _makeMethod('c:UnavailNested:m', 'm', nestedDep.asDeclaredType),
          ],
        );
        final availNested = _makeClass(
          'AvailNested',
          methods: [
            _makeMethod(
              'c:AvailNested:bad',
              'bad',
              nestedDep.asDeclaredType,
              availability: [_unconditionallyUnavailable],
            ),
            _makeMethod('c:AvailNested:good', 'good', intType),
          ],
        );

        final hostClass = _makeClass(
          'HostClass',
          methods: [
            _makeMethod(
              'c:HostClass:unavailMethod',
              'unavailMethod',
              methodDep.asDeclaredType,
              availability: [_unconditionallyUnavailable],
            ),
            _makeMethod('c:HostClass:availMethod', 'availMethod', intType),
          ],
          properties: [
            _makeProp(
              'c:HostClass:unavailProp',
              'unavailProp',
              propDep.asDeclaredType,
              availability: [_unconditionallyUnavailable],
            ),
            _makeProp('c:HostClass:availProp', 'availProp', intType),
          ],
          initializers: [
            _makeInit(
              'c:HostClass:unavailInit',
              availability: [_unconditionallyUnavailable],
              params: [Parameter(name: 'd', type: initDep.asDeclaredType)],
            ),
            _makeInit('c:HostClass:availInit'),
          ],
          nestedDeclarations: [unavailNested, availNested],
        );
        unavailNested.nestingParent = hostClass;
        availNested.nestingParent = hostClass;

        final enumUnavailNested = _makeClass(
          'EnumUnavailNested',
          availability: [_unconditionallyUnavailable],
          methods: [
            _makeMethod(
              'e:HostEnum:EnumUnavailNested:m',
              'm',
              nestedDep.asDeclaredType,
            ),
          ],
        );
        final enumAvailNested = _makeClass('EnumAvailNested');

        final hostEnum = _makeEnum(
          'HostEnum',
          cases: [
            _makeEnumCase('e:HostEnum:goodCase', 'goodCase'),
            _makeEnumCase(
              'e:HostEnum:badCase',
              'badCase',
              availability: [_unconditionallyUnavailable],
              params: [EnumCaseParam(name: 'd', type: caseDep.asDeclaredType)],
            ),
          ],
          methods: [
            _makeMethod(
              'e:HostEnum:unavailEnumMethod',
              'unavailEnumMethod',
              methodDep.asDeclaredType,
              availability: [_unconditionallyUnavailable],
            ),
            _makeMethod(
              'e:HostEnum:availEnumMethod',
              'availEnumMethod',
              intType,
            ),
          ],
          properties: [
            _makeProp(
              'e:HostEnum:unavailEnumProp',
              'unavailEnumProp',
              propDep.asDeclaredType,
              availability: [_unconditionallyUnavailable],
            ),
            _makeProp('e:HostEnum:availEnumProp', 'availEnumProp', intType),
          ],
          nestedDeclarations: [enumUnavailNested, enumAvailNested],
        );
        enumUnavailNested.nestingParent = hostEnum;
        enumAvailNested.nestingParent = hostEnum;

        final hostExt = _makeExtension(
          hostClass,
          methods: [
            _makeMethod(
              'c:HostClass:badExt',
              'badExt',
              extMethodReturnDep.asDeclaredType,
              availability: [_unconditionallyUnavailable],
              params: [
                Parameter(name: 'd', type: extMethodParamDep.asDeclaredType),
              ],
              isExtensionMember: true,
            ),
            _makeMethod(
              'c:HostClass:goodExt',
              'goodExt',
              intType,
              isExtensionMember: true,
            ),
          ],
          properties: [
            _makeProp(
              'c:HostClass:badExtProp',
              'badExtProp',
              extPropDep.asDeclaredType,
              availability: [_unconditionallyUnavailable],
              isExtensionMember: true,
            ),
            _makeProp(
              'c:HostClass:goodExtProp',
              'goodExtProp',
              intType,
              isExtensionMember: true,
            ),
          ],
          initializers: [
            _makeInit(
              'c:HostClass:badExtInit',
              availability: [_unconditionallyUnavailable],
              params: [Parameter(name: 'd', type: extInitDep.asDeclaredType)],
              isExtensionMember: true,
            ),
            _makeInit(
              'c:HostClass:goodExtInit',
              params: [Parameter(name: 'x', type: intType)],
              isExtensionMember: true,
            ),
          ],
        );

        final result = transform(
          context,
          [
            hostClass,
            hostEnum,
            hostExt,
            methodDep,
            propDep,
            initDep,
            caseDep,
            nestedDep,
            extMethodParamDep,
            extMethodReturnDep,
            extPropDep,
            extInitDep,
          ],
          visitors: [includeWhere((name) => !name.endsWith('Dep'))],
        );

        final classes = result.whereType<ClassDeclaration>().toList();
        expect(
          classes.map((c) => c.name),
          unorderedEquals(['HostClassWrapper', 'HostEnumWrapper']),
        );

        final hostWrapper = classes.singleWhere(
          (c) => c.name == 'HostClassWrapper',
        );
        expect(hostWrapper.methods.map((m) => m.name), equals(['availMethod']));
        expect(
          hostWrapper.properties.map((p) => p.name),
          equals(['availProp']),
        );
        expect(hostWrapper.initializers, hasLength(1));
        expect(hostWrapper.initializers.single.params, isEmpty);
        expect(hostWrapper.nestedDeclarations, hasLength(1));
        final nestedWrapper =
            hostWrapper.nestedDeclarations.single as ClassDeclaration;
        expect(nestedWrapper.name, equals('AvailNestedWrapper'));
        expect(nestedWrapper.methods.map((m) => m.name), equals(['good']));

        final enumWrapper = classes.singleWhere(
          (c) => c.name == 'HostEnumWrapper',
        );
        expect(
          enumWrapper.properties.map((p) => p.name),
          unorderedEquals(['goodCase', 'availEnumProp']),
        );
        expect(
          enumWrapper.methods.map((m) => m.name),
          equals(['availEnumMethod']),
        );
        expect(enumWrapper.nestedDeclarations, hasLength(1));
        expect(
          (enumWrapper.nestedDeclarations.single as ClassDeclaration).name,
          equals('EnumAvailNestedWrapper'),
        );

        final extensions = result.whereType<ExtensionDeclaration>().toList();
        expect(extensions, hasLength(1));
        final extWrapper = extensions.single;
        expect(extWrapper.methods.map((m) => m.name), equals(['goodExt']));
        expect(
          extWrapper.properties.map((p) => p.name),
          equals(['goodExtProp']),
        );
        expect(extWrapper.initializers, hasLength(1));
        expect(
          extWrapper.initializers.single.params.single.type.sameAs(intType),
          isTrue,
        );
      },
    );

    test('drops extension whose members are all unavailable without pulling in '
        'deps', () {
      final includedHost = _makeClass('IncludedHost');
      final excludedHost = _makeClass('ExcludedHost');
      final methodParamDep = _makeClass('MethodParamDep');
      final methodReturnDep = _makeClass('MethodReturnDep');
      final propDep = _makeClass('PropDep');
      final initDep = _makeClass('InitDep');
      final excludedExtDep = _makeClass('ExcludedExtDep');

      final includedHostExt = _makeExtension(
        includedHost,
        methods: [
          _makeMethod(
            'c:IncludedHost:unavailExtMethod',
            'unavailExtMethod',
            methodReturnDep.asDeclaredType,
            availability: [_unconditionallyUnavailable],
            params: [Parameter(name: 'd', type: methodParamDep.asDeclaredType)],
            isExtensionMember: true,
          ),
        ],
        properties: [
          _makeProp(
            'c:IncludedHost:unavailExtProp',
            'unavailExtProp',
            propDep.asDeclaredType,
            availability: [_unconditionallyUnavailable],
            isExtensionMember: true,
          ),
        ],
        initializers: [
          _makeInit(
            'c:IncludedHost:unavailExtInit',
            availability: [_unconditionallyUnavailable],
            params: [Parameter(name: 'd', type: initDep.asDeclaredType)],
            isExtensionMember: true,
          ),
        ],
      );

      final excludedHostExt = _makeExtension(
        excludedHost,
        methods: [
          _makeMethod(
            'c:ExcludedHost:unavailExtMethod',
            'unavailExtMethod',
            excludedExtDep.asDeclaredType,
            availability: [_unconditionallyUnavailable],
            isExtensionMember: true,
          ),
        ],
      );

      final result = transform(
        context,
        [
          includedHost,
          excludedHost,
          includedHostExt,
          excludedHostExt,
          methodParamDep,
          methodReturnDep,
          propDep,
          initDep,
          excludedExtDep,
        ],
        visitors: [
          includeByName({'IncludedHost'}),
        ],
      );

      expect(result.whereType<ExtensionDeclaration>(), isEmpty);
      expect(
        result.whereType<ClassDeclaration>().map((c) => c.name),
        equals(['IncludedHostWrapper']),
      );
    });

    test(
      'struct with explicit unavailable init does not synthesize implicit init',
      () {
        final struct = _makeStruct(
          'NoMemberwise',
          properties: [
            _makeProp(
              's:NoMemberwise:a',
              'a',
              intType,
              hasExplicitGetter: false,
            ),
          ],
          initializers: [
            _makeInit(
              's:NoMemberwise:init',
              availability: [_unconditionallyUnavailable],
              params: [Parameter(name: 'a', type: intType)],
            ),
          ],
        );

        final result =
            transform(context, [struct], visitors: [includeAll]).single
                as ClassDeclaration;

        expect(result.initializers, isEmpty);
        expect(result.properties.map((p) => p.name), equals(['a']));
      },
    );

    test(
      'preserves mixed wildcard+platform availability, platform unavailable, '
      'and wildcard deprecated declarations',
      () {
        final mixed = _makeClass(
          'MixedAvail',
          availability: [_wildcardDeprecated, _iosUnavailable],
        );
        final iosUnavail = _makeClass(
          'IosUnavail',
          availability: [_iosUnavailable],
        );
        final deprecated = _makeClass(
          'WildcardDeprecated',
          availability: [_wildcardDeprecated],
        );

        final result = transform(
          context,
          [mixed, iosUnavail, deprecated],
          visitors: [includeAll],
        );

        expect(
          result.whereType<ClassDeclaration>().map((c) => c.name),
          unorderedEquals([
            'MixedAvailWrapper',
            'IosUnavailWrapper',
            'WildcardDeprecatedWrapper',
          ]),
        );
      },
    );

    test('extension targeting an unavailable class does not resurrect it', () {
      final unavailClass = _makeClass(
        'UnavailTarget',
        availability: [_unconditionallyUnavailable],
      );
      final normalExtOnUnavail = _makeExtension(
        unavailClass,
        methods: [
          _makeMethod(
            'c:UnavailTarget:m',
            'm',
            intType,
            isExtensionMember: true,
          ),
        ],
      );

      final result = transform(
        context,
        [normalExtOnUnavail, unavailClass],
        visitors: [includeAll],
      );

      expect(result, isEmpty);
    });

    test('drops available nested type inside an unavailable outer class', () {
      final inner = _makeClass('Inner');
      final outer = _makeClass(
        'Outer',
        availability: [_unconditionallyUnavailable],
        nestedDeclarations: [inner],
      );
      inner.nestingParent = outer;

      final result = transform(context, [outer], visitors: [includeAll]);

      expect(result, isEmpty);
    });

    test('extension targeting available nested type inside unavailable outer '
        'class does not resurrect either', () {
      final extDep = _makeClass('ExtDep');
      final inner = _makeClass('Inner');
      final outer = _makeClass(
        'Outer',
        availability: [_unconditionallyUnavailable],
        nestedDeclarations: [inner],
      );
      inner.nestingParent = outer;

      final extOnInner = _makeExtension(
        inner,
        methods: [
          _makeMethod(
            'c:Outer:Inner:extM',
            'extM',
            extDep.asDeclaredType,
            isExtensionMember: true,
          ),
        ],
      );

      final result = transform(
        context,
        [extOnInner, outer, extDep],
        visitors: [includeWhere((name) => name != 'ExtDep')],
      );

      expect(result, isEmpty);
    });

    test('visitors never see top-level unavailable declarations, their nested '
        'types, or extensions targeting them', () {
      final availClass = _makeClass('AvailClass');
      final nestedInUnavail = _makeClass('NestedInUnavail');
      final unavailClass = _makeClass(
        'UnavailClass',
        availability: [_unconditionallyUnavailable],
        nestedDeclarations: [nestedInUnavail],
      );
      nestedInUnavail.nestingParent = unavailClass;

      final unavailStruct = _makeStruct(
        'UnavailStruct',
        availability: [_unconditionallyUnavailable],
      );
      final unavailEnum = _makeEnum(
        'UnavailEnum',
        availability: [_unconditionallyUnavailable],
      );
      final unavailFunc = GlobalFunctionDeclaration(
        id: 'f:unavailFunc',
        name: 'unavailFunc',
        source: null,
        availability: [_unconditionallyUnavailable],
        params: [],
        returnType: intType,
      );
      final unavailVar = GlobalVariableDeclaration(
        id: 'v:unavailVar',
        name: 'unavailVar',
        source: null,
        availability: [_unconditionallyUnavailable],
        type: intType,
        isConstant: true,
        throws: false,
        async: false,
      );
      final unavailExtOnAvail = _makeExtension(
        availClass,
        availability: [_unconditionallyUnavailable],
      );
      final extOnUnavail = _makeExtension(unavailClass);
      final extOnNestedInUnavail = _makeExtension(nestedInUnavail);

      final visited = <String>[];
      final result = transform(
        context,
        [
          availClass,
          unavailClass,
          nestedInUnavail,
          unavailStruct,
          unavailEnum,
          unavailFunc,
          unavailVar,
          unavailExtOnAvail,
          extOnUnavail,
          extOnNestedInUnavail,
        ],
        visitors: [
          Visitor(
            compound: (node) {
              visited.add('Compound:${node.originalName}');
              node.isIncluded = true;
            },
            func: (node) {
              visited.add('Func:${node.originalName}');
              node.isIncluded = true;
            },
            global: (node) {
              visited.add('Global:${node.originalName}');
              node.isIncluded = true;
            },
            extension: (node) {
              visited.add('Extension:${node.extendedType.originalName}');
              node.isIncluded = true;
            },
          ),
        ],
      );

      expect(visited, equals(['Compound:AvailClass']));
      expect(
        result.whereType<ClassDeclaration>().map((c) => c.name),
        equals(['AvailClassWrapper']),
      );
    });
  });

  group('overload deduplication with unavailable siblings', () {
    void expectMethodOverloadPreserved({required bool availableFirst}) {
      const classId = 'c:Host';
      const availId = 'c:Host:fooInt';
      const unavailId = 'c:Host:fooString';
      final orderedIds = availableFirst
          ? [availId, unavailId]
          : [unavailId, availId];

      final result = _parseAndTransformSymbolgraph(
        context,
        symbols: [
          _compoundSymbolJson(
            kind: 'swift.class',
            keyword: 'class',
            id: classId,
            name: 'Host',
          ),
          _methodSymbolJson(
            id: availId,
            name: 'foo',
            paramName: 'x',
            paramType: 'Int',
            paramTypeId: 's:Si',
          ),
          _methodSymbolJson(
            id: unavailId,
            name: 'foo',
            paramName: 'x',
            paramType: 'String',
            paramTypeId: 's:SS',
            unavailable: true,
          ),
        ],
        relationships: [
          for (final id in orderedIds) _memberOfRelation(id, classId),
        ],
      );

      final wrapper = result.whereType<ClassDeclaration>().single;
      expect(wrapper.name, equals('HostWrapper'));
      expect(wrapper.methods, hasLength(1));
      final method = wrapper.methods.single;
      expect(method.fullName, equals('foo:x'));
      expect(method.params.single.type.sameAs(intType), isTrue);
    }

    test('preserves available method overload when it appears before an '
        'unavailable overload with the same fullName', () {
      expectMethodOverloadPreserved(availableFirst: true);
    });

    test('preserves available method overload when it appears after an '
        'unavailable overload with the same fullName', () {
      expectMethodOverloadPreserved(availableFirst: false);
    });

    void expectInitializerOverloadPreserved({required bool availableFirst}) {
      const structId = 's:Box';
      const propId = 's:Box:v';
      const availId = 's:Box:initInt';
      const unavailId = 's:Box:initString';
      final orderedInitIds = availableFirst
          ? [availId, unavailId]
          : [unavailId, availId];

      final result = _parseAndTransformSymbolgraph(
        context,
        symbols: [
          _compoundSymbolJson(
            kind: 'swift.struct',
            keyword: 'struct',
            id: structId,
            name: 'Box',
          ),
          _storedPropertySymbolJson(
            id: propId,
            name: 'v',
            typeName: 'Int',
            typeId: 's:Si',
          ),
          _initSymbolJson(
            id: availId,
            paramName: 'x',
            paramType: 'Int',
            paramTypeId: 's:Si',
          ),
          _initSymbolJson(
            id: unavailId,
            paramName: 'x',
            paramType: 'String',
            paramTypeId: 's:SS',
            unavailable: true,
          ),
        ],
        relationships: [
          _memberOfRelation(propId, structId),
          for (final id in orderedInitIds) _memberOfRelation(id, structId),
        ],
      );

      final wrapper = result.whereType<ClassDeclaration>().single;
      expect(wrapper.name, equals('BoxWrapper'));
      expect(wrapper.initializers, hasLength(1));
      final init = wrapper.initializers.single;
      expect(init.fullName, equals('init:x'));
      expect(init.params.single.type.sameAs(intType), isTrue);
    }

    test('preserves available initializer overload when it appears before an '
        'unavailable overload with the same fullName', () {
      expectInitializerOverloadPreserved(availableFirst: true);
    });

    test('preserves available initializer overload when it appears after an '
        'unavailable overload with the same fullName', () {
      expectInitializerOverloadPreserved(availableFirst: false);
    });

    test('does not pull in parameter type of dropped duplicate overload as a '
        'transitive dependency', () {
      final droppedDep = _makeClass('DroppedDep');
      final host = _makeClass(
        'Host',
        methods: [
          _makeMethod(
            'c:Host:fooDropped',
            'foo',
            voidType,
            params: [Parameter(name: 'x', type: droppedDep.asDeclaredType)],
          ),
          _makeMethod(
            'c:Host:fooInt',
            'foo',
            voidType,
            params: [Parameter(name: 'x', type: intType)],
          ),
        ],
        initializers: [
          _makeInit(
            'c:Host:initDropped',
            params: [Parameter(name: 'x', type: droppedDep.asDeclaredType)],
          ),
          _makeInit(
            'c:Host:initInt',
            params: [Parameter(name: 'x', type: intType)],
          ),
        ],
      );

      final result = transform(
        context,
        [host, droppedDep],
        visitors: [
          includeByName({'Host'}),
        ],
      );

      expect(result.map((d) => d.name), equals(['HostWrapper']));
      final wrapper = result.whereType<ClassDeclaration>().single;
      expect(wrapper.methods, hasLength(1));
      expect(wrapper.methods.single.params.single.type.sameAs(intType), isTrue);
      expect(wrapper.initializers, hasLength(1));
      expect(
        wrapper.initializers.single.params.single.type.sameAs(intType),
        isTrue,
      );
    });

    test('deduplicates overloads on manually constructed AST including nested '
        'compounds', () {
      final inner = _makeClass(
        'Inner',
        methods: [
          _makeMethod(
            'c:Inner:barInt',
            'bar',
            voidType,
            params: [Parameter(name: 'x', type: intType)],
          ),
          _makeMethod(
            'c:Inner:barDouble',
            'bar',
            voidType,
            params: [Parameter(name: 'x', type: doubleType)],
          ),
          _makeMethod(
            'c:Inner:barUnavail',
            'bar',
            voidType,
            availability: [_unconditionallyUnavailable],
            params: [Parameter(name: 'x', type: stringType)],
          ),
        ],
        initializers: [
          _makeInit(
            'c:Inner:initInt',
            params: [Parameter(name: 'x', type: intType)],
          ),
          _makeInit(
            'c:Inner:initUnavail',
            availability: [_unconditionallyUnavailable],
            params: [Parameter(name: 'x', type: stringType)],
          ),
        ],
      );
      final outer = _makeClass('Outer', nestedDeclarations: [inner]);
      outer.nestedDeclarations.fillNestingParents(outer);

      final result = transform(context, [outer], visitors: [includeAll]);

      final outerWrapper = result.whereType<ClassDeclaration>().single;
      final innerWrapper =
          outerWrapper.nestedDeclarations.single as ClassDeclaration;
      expect(innerWrapper.name, equals('InnerWrapper'));
      expect(innerWrapper.methods, hasLength(1));
      expect(
        innerWrapper.methods.single.params.single.type.sameAs(doubleType),
        isTrue,
      );
      expect(innerWrapper.initializers, hasLength(1));
      expect(
        innerWrapper.initializers.single.params.single.type.sameAs(intType),
        isTrue,
      );
    });
  });

  group('interaction with per-node isIncluded flags', () {
    test('ignores isIncluded = true on unavailable declarations and extensions '
        'targeting unavailable types', () {
      final extDep = _makeClass('ExtDep');
      final unavailClass = _makeClass(
        'UnavailClass',
        availability: [_unconditionallyUnavailable],
        isIncluded: true,
      );
      final unavailFunc = GlobalFunctionDeclaration(
        id: 'f:unavailFunc',
        name: 'unavailFunc',
        source: null,
        availability: [_unconditionallyUnavailable],
        params: const [],
        returnType: extDep.asDeclaredType,
        isIncluded: true,
      );
      final unavailVar = GlobalVariableDeclaration(
        id: 'v:unavailVar',
        name: 'unavailVar',
        source: null,
        availability: [_unconditionallyUnavailable],
        type: extDep.asDeclaredType,
        isConstant: true,
        throws: false,
        async: false,
        isIncluded: true,
      );

      final inner = _makeClass('Inner', isIncluded: true);
      final outer = _makeClass(
        'Outer',
        availability: [_unconditionallyUnavailable],
        nestedDeclarations: [inner],
        isIncluded: true,
      );
      inner.nestingParent = outer;

      final extOnUnavail = _makeExtension(
        unavailClass,
        isIncluded: true,
        methods: [
          _makeMethod(
            'c:UnavailClass:extM',
            'extM',
            extDep.asDeclaredType,
            isExtensionMember: true,
          ),
        ],
      );
      final extOnInner = _makeExtension(
        inner,
        isIncluded: true,
        methods: [
          _makeMethod(
            'c:Outer:Inner:extM',
            'extM',
            extDep.asDeclaredType,
            isExtensionMember: true,
          ),
        ],
      );

      final result = transform(context, [
        extOnUnavail,
        extOnInner,
        unavailClass,
        unavailFunc,
        unavailVar,
        outer,
        extDep,
      ]);

      expect(result, isEmpty);
    });

    test('all-unavailable extension with isIncluded = true does not orphan-'
        'stub an excluded available target', () {
      final target = _makeClass('Target', isIncluded: false);
      final extDep = _makeClass('ExtDep', isIncluded: false);
      final ext = _makeExtension(
        target,
        isIncluded: true,
        methods: [
          _makeMethod(
            'c:Target:unavailExt',
            'unavailExt',
            extDep.asDeclaredType,
            availability: [_unconditionallyUnavailable],
            isExtensionMember: true,
          ),
        ],
      );

      final result = transform(context, [ext, target, extDep]);

      expect(result, isEmpty);
    });

    test('excluded overload after included overload with same fullName does '
        'not shadow the included overload', () {
      final droppedDep = _makeClass('DroppedDep');
      final host = _makeClass(
        'Host',
        isIncluded: true,
        methods: [
          _makeMethod(
            'c:Host:fooInt',
            'foo',
            voidType,
            params: [Parameter(name: 'x', type: intType)],
            isIncluded: true,
          ),
          _makeMethod(
            'c:Host:fooDropped',
            'foo',
            voidType,
            params: [Parameter(name: 'x', type: droppedDep.asDeclaredType)],
            isIncluded: false,
          ),
        ],
        initializers: [
          _makeInit(
            'c:Host:initInt',
            params: [Parameter(name: 'x', type: intType)],
            isIncluded: true,
          ),
          _makeInit(
            'c:Host:initDropped',
            params: [Parameter(name: 'x', type: droppedDep.asDeclaredType)],
            isIncluded: false,
          ),
        ],
      );

      final result = transform(context, [host, droppedDep]);

      expect(result.map((d) => d.name), equals(['HostWrapper']));
      final wrapper = result.whereType<ClassDeclaration>().single;
      expect(wrapper.methods, hasLength(1));
      expect(wrapper.methods.single.fullName, equals('foo:x'));
      expect(wrapper.methods.single.params.single.type.sameAs(intType), isTrue);
      expect(wrapper.initializers, hasLength(1));
      expect(wrapper.initializers.single.fullName, equals('init:x'));
      expect(
        wrapper.initializers.single.params.single.type.sameAs(intType),
        isTrue,
      );
    });
  });

  group('end-to-end Swift unavailable filtering', testOn: 'mac-os', () {
    late Directory tempDir;

    const swiftSource = '''
import Foundation

@available(*, unavailable)
public class UnavailClass {
  public init() {}
  public class NestedInUnavail {
    public init() {}
  }
}

@available(*, unavailable, message: "No longer exists")
public struct UnavailStruct {
  public var x: Int
}

@available(*, unavailable, message: "Removed")
public enum UnavailEnum {
  case gone
}

@available(*, unavailable)
public func unavailGlobalFunc() -> Int { return 1 }

@available(*, unavailable)
public var unavailGlobalVar: Int { return 1 }

@available(*, deprecated, message: "Still usable")
public func deprecatedGlobalFunc() -> Int { return 42 }

@available(iOS, unavailable)
@available(macOS, introduced: 10.15)
public class MacOnlyClass {
  public init() {}
  public func macValue() -> Int { return 7 }
}

public class HostClass {
  public init() {}

  @available(*, unavailable)
  public init(unavailArg: Int) {}

  @available(*, unavailable, message: "use availProp")
  public var unavailProp: Int { return 1 }

  @available(*, unavailable)
  public static var unavailStaticProp: Int = 1

  public var availProp: Int = 2

  @available(*, unavailable)
  public func unavailMethod() -> Int { return 1 }

  @available(*, unavailable)
  public static func unavailStaticMethod() -> Int { return 1 }

  public func availMethod() -> Int { return 3 }

  @available(*, unavailable)
  public class UnavailNested {
    public init() {}
  }

  public class AvailNested {
    public init() {}

    @available(*, unavailable)
    public func unavailNestedMethod() -> Int { return 1 }

    public func availNestedMethod() -> Int { return 4 }
  }
}

@available(*, unavailable)
public extension HostClass {
  func methodInUnavailExt() -> Int { return 1 }
}

public extension HostClass {
  @available(*, unavailable)
  func unavailMethodInNormalExt() -> Int { return 1 }

  func availMethodInNormalExt() -> Int { return 5 }
}

public enum HostEnum {
  case goodCase
  case goodPayload(Int)

  @available(*, unavailable)
  case badCase

  @available(*, unavailable, message: "removed")
  case badPayload(Int)
}

public struct StructWithUnavailInit {
  public var a: Int

  @available(*, unavailable)
  public init(a: Int) {
    self.a = a
  }
}

public struct StructWithUnavailComputedProp {
  public var a: Int

  @available(*, unavailable)
  public var computedUnavail: Int { return 1 }

  @available(*, unavailable)
  public static var staticUnavail: Int = 1
}
''';

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync(
        'swift2objc_filter_unavailable_',
      );
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('filters unavailable symbols present in symbolgraph JSON and compiles '
        'cleanly', () async {
      // swiftc -emit-symbol-graph omits @available(*, unavailable) symbols in
      // user Swift files, while Apple SDK symbolgraphs (e.g. Foundation)
      // include entries with {"domain": "*", "isUnconditionallyUnavailable":
      // true}. Generate a real symbolgraph without the unavailable markers,
      // inject them into the JSON, run Swift2ObjCGenerator via
      // JsonFileInputConfig, and compile the output against real Swift where
      // those symbols are genuinely @available(*, unavailable).
      final strictInputFile = p.join(tempDir.path, 'strict_input.swift');
      File(strictInputFile).writeAsStringSync(swiftSource);

      final unannotatedSwift = swiftSource.replaceAll(
        RegExp(r'@available\(\*, unavailable[^\)]*\)\n'),
        '',
      );
      final unannotatedFile = p.join(tempDir.path, 'unannotated.swift');
      File(unannotatedFile).writeAsStringSync(unannotatedSwift);

      final extractDir = Directory(p.join(tempDir.path, 'extract'))
        ..createSync();
      final extractResult = await Process.run('swiftc', [
        unannotatedFile,
        '-emit-module',
        '-emit-symbol-graph',
        '-emit-symbol-graph-dir',
        extractDir.path,
        '-module-name',
        'unavail_json_test',
      ], workingDirectory: extractDir.path);
      expect(
        extractResult.exitCode,
        0,
        reason: '${extractResult.stdout}\n${extractResult.stderr}',
      );

      final jsonFile = File(
        p.join(extractDir.path, 'unavail_json_test.symbols.json'),
      );
      final sg =
          jsonDecode(jsonFile.readAsStringSync()) as Map<String, Object?>;
      (sg['module'] as Map<String, Object?>)['name'] = 'Foundation';

      const unavailableNames = {
        'UnavailClass',
        'UnavailStruct',
        'UnavailEnum',
        'unavailGlobalFunc',
        'unavailGlobalVar',
        'unavailProp',
        'unavailStaticProp',
        'unavailMethod',
        'unavailStaticMethod',
        'UnavailNested',
        'unavailNestedMethod',
        'methodInUnavailExt',
        'unavailMethodInNormalExt',
        'badCase',
        'badPayload',
        'computedUnavail',
        'staticUnavail',
      };
      const unavailableTitles = {'init(unavailArg:)', 'init(a:)'};

      var markedCount = 0;
      for (final symbol in sg['symbols'] as List<Object?>) {
        final map = symbol as Map<String, Object?>;
        final pathComponents = (map['pathComponents'] as List<Object?>)
            .cast<String>();
        final title = (map['names'] as Map<String, Object?>)['title'] as String;
        final baseName = pathComponents.last.split('(').first;
        final isUnavailable =
            unavailableNames.contains(baseName) ||
            unavailableTitles.contains(title);
        if (isUnavailable) {
          map['availability'] = [
            {'domain': '*', 'isUnconditionallyUnavailable': true},
          ];
          markedCount++;
        }
      }
      expect(markedCount, greaterThanOrEqualTo(unavailableNames.length + 2));

      final mutatedJsonFile = File(p.join(tempDir.path, 'mutated.symbols.json'))
        ..writeAsStringSync(jsonEncode(sg));
      final outputFile = p.join(tempDir.path, 'json_output.swift');
      final workDir = Directory(p.join(tempDir.path, 'json_work'))
        ..createSync();

      final severeLogs = <LogRecord>[];
      final logger = Logger.detached('filter_unavailable_json_test')
        ..level = Level.ALL;
      logger.onRecord.listen((record) {
        if (record.level >= Level.SEVERE) {
          severeLogs.add(record);
        }
      });

      await Swift2ObjCGenerator(
        inputs: [JsonFileInputConfig(jsonFile: mutatedJsonFile.uri)],
        outputFile: Uri.file(outputFile),
        tempDir: workDir.uri,
        visitors: [includeAll],
      ).generate(logger: logger);

      expect(severeLogs, isEmpty);

      await expectValidSwift([strictInputFile, outputFile]);
      final output = File(outputFile).readAsStringSync();

      for (final name in unavailableNames) {
        expect(output, isNot(contains(name)));
      }
      expect(output, isNot(contains('NestedInUnavail')));
      expect(output, isNot(contains('unavailArg')));
      expect(output, isNot(contains('@available(*, unavailable)')));

      // Struct whose ONLY explicit init is @available(*, unavailable) must
      // not synthesize a bogus memberwise init.
      expect(output, contains('class StructWithUnavailInitWrapper'));
      expect(output, isNot(contains('StructWithUnavailInit(a:')));

      // Struct with unavailable computed/static props still synthesizes its
      // valid memberwise init for stored property `a`.
      expect(output, contains('class StructWithUnavailComputedPropWrapper'));
      expect(output, contains('StructWithUnavailComputedProp(a: a)'));

      // Available, deprecated, and platform-specific declarations survive.
      expect(output, contains('deprecatedGlobalFunc'));
      expect(output, contains('class MacOnlyClassWrapper'));
      expect(output, contains('@available(iOS, unavailable)'));
      expect(output, contains('@available(macOS, introduced: 10.15)'));
      expect(output, contains('availProp'));
      expect(output, contains('availMethod'));
      expect(output, contains('class AvailNestedWrapper'));
      expect(output, contains('availNestedMethod'));
      expect(output, contains('availMethodInNormalExt'));
      expect(output, contains('goodCase'));
      expect(output, contains('goodPayload'));
    }, timeout: const Timeout(Duration(minutes: 5)));
  });
}
