// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

// Regression tests for https://github.com/dart-lang/native/issues/4033.

import 'package:logging/logging.dart';
import 'package:swift2objc/src/ast/ast.dart';
import 'package:swift2objc/src/config.dart';
import 'package:swift2objc/src/context.dart';
import 'package:swift2objc/src/generator/generator.dart';
import 'package:swift2objc/src/parser/json.dart';
import 'package:swift2objc/src/parser/parser.dart';
import 'package:swift2objc/src/transformer/transformer.dart';
import 'package:test/test.dart';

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

Map<String, Object?> _classSymbolJson({
  required String id,
  required String name,
}) => {
  'kind': {'identifier': 'swift.class'},
  'identifier': {'precise': id},
  'declarationFragments': [
    {'kind': 'keyword', 'spelling': 'class'},
    {'kind': 'text', 'spelling': ' '},
    {'kind': 'identifier', 'spelling': name},
  ],
};

Map<String, Object?> _propertySymbolJson({
  required String id,
  required String name,
  required String typeName,
  required String typeId,
  bool isExtensionMember = false,
  bool hasSetter = false,
}) {
  final typeFragments = [
    {'kind': 'keyword', 'spelling': 'var'},
    {'kind': 'text', 'spelling': ' '},
    {'kind': 'identifier', 'spelling': name},
    {'kind': 'text', 'spelling': ': '},
    _typeFragment(typeName, typeId),
  ];
  return {
    'kind': {'identifier': 'swift.property'},
    'identifier': {'precise': id},
    'declarationFragments': [
      ...typeFragments,
      if (hasSetter) ...[
        {'kind': 'text', 'spelling': ' { '},
        {'kind': 'keyword', 'spelling': 'get'},
        {'kind': 'text', 'spelling': ' '},
        {'kind': 'keyword', 'spelling': 'set'},
        {'kind': 'text', 'spelling': ' }'},
      ],
    ],
    'names': {'subHeading': typeFragments},
    if (isExtensionMember) 'swiftExtension': <String, Object?>{},
  };
}

Map<String, Object?> _methodSymbolJson({
  required String id,
  required String name,
  bool isExtensionMember = false,
}) => {
  'kind': {'identifier': 'swift.method'},
  'identifier': {'precise': id},
  'declarationFragments': [
    {'kind': 'keyword', 'spelling': 'func'},
    {'kind': 'text', 'spelling': ' '},
    {'kind': 'identifier', 'spelling': name},
    {'kind': 'text', 'spelling': '() -> '},
    _typeFragment('Int', 's:Si'),
  ],
  'functionSignature': {
    'returns': [_typeFragment('Int', 's:Si')],
  },
  if (isExtensionMember) 'swiftExtension': <String, Object?>{},
};

List<Declaration> _parseFixture(Context context) {
  const clErrorClassId = 'c:CLError';
  const clErrorDomainId = 'c:CLError:errorDomain';
  const clErrorCodeId = 'c:CLError:errorCode';
  const clErrorCodeDuplicateId = 'c:CLError:errorCodeDuplicate';
  const clExtensionDomainId = 'c:CLError:ext:errorDomain';
  const clExtensionCodeId = 'c:CLError:ext:errorCode';
  const clExtensionRecoveryId = 'c:CLError:ext:recoverySuggestion';
  const clExtensionRecoveryDuplicateId =
      'c:CLError:ext:recoverySuggestionDuplicate';
  const clExtensionHelpId = 'c:CLError:ext:helpAnchor';
  const clExtensionMethodId = 'c:CLError:ext:extensionDescription';

  const skErrorClassId = 'c:SKError';
  const skErrorDomainId = 'c:SKError:errorDomain';
  const skExtensionDomainId = 'c:SKError:ext:errorDomain';
  const skExtensionExtraId = 'c:SKError:ext:extraProperty';

  final inputConfig = JsonFileInputConfig(
    jsonFile: Uri.file('test.symbols.json'),
  );
  final symbolgraph = ParsedSymbolgraph()
    ..merge(
      parseSymbolgraph(
        inputConfig,
        Json({
          'module': {'name': 'TestModule'},
          'symbols': [
            _classSymbolJson(id: clErrorClassId, name: 'CLError'),
            _classSymbolJson(id: skErrorClassId, name: 'SKError'),
            _propertySymbolJson(
              id: clErrorDomainId,
              name: 'errorDomain',
              typeName: 'String',
              typeId: 's:SS',
              hasSetter: true,
            ),
            _propertySymbolJson(
              id: clErrorCodeId,
              name: 'errorCode',
              typeName: 'Int',
              typeId: 's:Si',
            ),
            _propertySymbolJson(
              id: clErrorCodeDuplicateId,
              name: 'errorCode',
              typeName: 'String',
              typeId: 's:SS',
            ),
            _propertySymbolJson(
              id: clExtensionDomainId,
              name: 'errorDomain',
              typeName: 'String',
              typeId: 's:SS',
              isExtensionMember: true,
            ),
            _propertySymbolJson(
              id: clExtensionCodeId,
              name: 'errorCode',
              typeName: 'String',
              typeId: 's:SS',
              isExtensionMember: true,
            ),
            _propertySymbolJson(
              id: clExtensionRecoveryId,
              name: 'recoverySuggestion',
              typeName: 'String',
              typeId: 's:SS',
              isExtensionMember: true,
            ),
            _propertySymbolJson(
              id: clExtensionRecoveryDuplicateId,
              name: 'recoverySuggestion',
              typeName: 'Int',
              typeId: 's:Si',
              isExtensionMember: true,
            ),
            _propertySymbolJson(
              id: clExtensionHelpId,
              name: 'helpAnchor',
              typeName: 'String',
              typeId: 's:SS',
              isExtensionMember: true,
              hasSetter: true,
            ),
            _methodSymbolJson(
              id: clExtensionMethodId,
              name: 'extensionDescription',
              isExtensionMember: true,
            ),
            _propertySymbolJson(
              id: skErrorDomainId,
              name: 'errorDomain',
              typeName: 'Int',
              typeId: 's:Si',
            ),
            _propertySymbolJson(
              id: skExtensionDomainId,
              name: 'errorDomain',
              typeName: 'String',
              typeId: 's:SS',
              isExtensionMember: true,
            ),
            _propertySymbolJson(
              id: skExtensionExtraId,
              name: 'extraProperty',
              typeName: 'Int',
              typeId: 's:Si',
              isExtensionMember: true,
            ),
          ],
          'relationships': [
            _memberOfRelation(clErrorDomainId, clErrorClassId),
            _memberOfRelation(clErrorCodeId, clErrorClassId),
            _memberOfRelation(clErrorCodeDuplicateId, clErrorClassId),
            _memberOfRelation(clExtensionDomainId, clErrorClassId),
            _memberOfRelation(clExtensionCodeId, clErrorClassId),
            _memberOfRelation(clExtensionRecoveryId, clErrorClassId),
            _memberOfRelation(clExtensionRecoveryDuplicateId, clErrorClassId),
            _memberOfRelation(clExtensionHelpId, clErrorClassId),
            _memberOfRelation(clExtensionMethodId, clErrorClassId),
            _memberOfRelation(skErrorDomainId, skErrorClassId),
            _memberOfRelation(skExtensionDomainId, skErrorClassId),
            _memberOfRelation(skExtensionExtraId, skErrorClassId),
          ],
        }),
      ),
    );
  return parseDeclarations(context, symbolgraph);
}

int _countOccurrences(String source, String pattern) =>
    pattern.allMatches(source).length;

void main() {
  final context = Context(Logger.root);

  group('duplicate property parsing', () {
    test('dedupes compound and extension properties by name, keeps first, and '
        'skips extension redeclarations of base properties', () {
      final declarations = _parseFixture(context);
      final classes = declarations.whereType<ClassDeclaration>().toList();
      final extensions = declarations
          .whereType<ExtensionDeclaration>()
          .toList();

      final clError = classes.singleWhere((c) => c.name == 'CLError');
      expect(
        clError.properties.map((p) => (p.id, p.name)),
        equals([
          ('c:CLError:errorDomain', 'errorDomain'),
          ('c:CLError:errorCode', 'errorCode'),
        ]),
      );
      expect(clError.properties[0].type.sameAs(stringType), isTrue);
      expect(clError.properties[0].hasSetter, isTrue);
      expect(clError.properties[1].type.sameAs(intType), isTrue);

      final clExtension = extensions.singleWhere((e) => e.name == 'CLError');
      expect(
        clExtension.properties.map((p) => (p.id, p.name)),
        equals([
          ('c:CLError:ext:recoverySuggestion', 'recoverySuggestion'),
          ('c:CLError:ext:helpAnchor', 'helpAnchor'),
        ]),
      );
      expect(clExtension.properties[0].type.sameAs(stringType), isTrue);
      expect(clExtension.properties[1].type.sameAs(stringType), isTrue);
      expect(clExtension.properties[1].hasSetter, isTrue);
      expect(
        clExtension.methods.map((m) => m.name),
        equals(['extensionDescription']),
      );

      final skError = classes.singleWhere((c) => c.name == 'SKError');
      expect(skError.properties.map((p) => p.name), equals(['errorDomain']));
      expect(skError.properties.single.type.sameAs(intType), isTrue);

      final skExtension = extensions.singleWhere((e) => e.name == 'SKError');
      expect(
        skExtension.properties.map((p) => p.name),
        equals(['extraProperty']),
      );
      expect(skExtension.properties.single.type.sameAs(intType), isTrue);
    });

    test('transformed wrappers and extensions have unique property names and '
        'generate one property per name', () {
      final declarations = _parseFixture(context);
      final transformed = transform(context, declarations, filter: (_) => true);

      final wrappers = transformed.whereType<ClassDeclaration>().toList();
      final clWrapper = wrappers.singleWhere((c) => c.name == 'CLErrorWrapper');
      expect(
        clWrapper.properties.map((p) => p.name),
        equals(['errorCode', 'errorDomain']),
      );
      expect(clWrapper.properties[0].type.sameAs(intType), isTrue);
      expect(clWrapper.properties[1].type.sameAs(stringType), isTrue);
      expect(clWrapper.properties[1].hasSetter, isTrue);

      final skWrapper = wrappers.singleWhere((c) => c.name == 'SKErrorWrapper');
      expect(skWrapper.properties.map((p) => p.name), equals(['errorDomain']));
      expect(skWrapper.properties.single.type.sameAs(intType), isTrue);

      final extensions = transformed.whereType<ExtensionDeclaration>().toList();
      final clExtension = extensions.singleWhere(
        (e) => e.extendedType.declaration.name == 'CLErrorWrapper',
      );
      expect(
        clExtension.properties.map((p) => p.name),
        equals(['helpAnchor', 'recoverySuggestion']),
      );
      expect(clExtension.properties[0].hasSetter, isTrue);
      expect(
        clExtension.methods.map((m) => m.name),
        equals(['extensionDescription']),
      );
      expect(
        clExtension.properties
            .map((p) => p.name)
            .toSet()
            .intersection(clWrapper.properties.map((p) => p.name).toSet()),
        isEmpty,
      );

      final skExtension = extensions.singleWhere(
        (e) => e.extendedType.declaration.name == 'SKErrorWrapper',
      );
      expect(
        skExtension.properties.map((p) => p.name),
        equals(['extraProperty']),
      );

      final generated = generate(transformed);
      expect(
        _countOccurrences(generated, 'public var errorDomain: String {'),
        1,
      );
      expect(_countOccurrences(generated, 'public var errorDomain: Int {'), 1);
      expect(_countOccurrences(generated, 'public var errorCode: Int {'), 1);
      expect(_countOccurrences(generated, 'public var errorCode: String {'), 0);
      expect(
        _countOccurrences(generated, 'public var recoverySuggestion: String {'),
        1,
      );
      expect(
        _countOccurrences(generated, 'public var recoverySuggestion: Int {'),
        0,
      );
      expect(
        _countOccurrences(generated, 'public var helpAnchor: String {'),
        1,
      );
      expect(
        _countOccurrences(generated, 'public var extraProperty: Int {'),
        1,
      );
      expect(
        _countOccurrences(generated, 'public func extensionDescription()'),
        1,
      );
    });
  });
}
