// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:convert';

import 'package:logging/logging.dart';
import 'package:swift2objc/src/ast/ast.dart';
import 'package:swift2objc/src/config.dart';
import 'package:swift2objc/src/context.dart';
import 'package:swift2objc/src/parser/json.dart';
import 'package:swift2objc/src/parser/parse_typealias.dart';
import 'package:swift2objc/src/parser/parser.dart';
import 'package:swift2objc/src/transformer/transformer.dart';
import 'package:test/test.dart';

Map<String, Object?> _fragment(String kind, String spelling, [String? id]) => {
  'kind': kind,
  'spelling': spelling,
  'preciseIdentifier': ?id,
};

Map<String, Object?> _typealiasSymbol(
  String id,
  String name,
  List<Map<String, Object?>> fragments,
) => {
  'kind': {'identifier': 'swift.typealias'},
  'identifier': {'precise': id},
  'declarationFragments': fragments,
};

Map<String, Object?> _symbolgraph(List<Map<String, Object?>> symbols) => {
  'module': {'name': 'TestModule'},
  'symbols': symbols,
  'relationships': [],
};

ParsedSymbolgraph _parseSymbolgraph(List<Map<String, Object?>> symbols) =>
    ParsedSymbolgraph()..merge(
      parseSymbolgraph(
        const FilesInputConfig(files: [], tempModuleName: 'test'),
        Json(jsonDecode(jsonEncode(_symbolgraph(symbols)))),
      ),
    );

void main() {
  final context = Context(Logger.root);

  group('parseTypealiasDeclaration', () {
    test('parses generic typealias with concrete target', () {
      final fragments = [
        _fragment('keyword', 'typealias'),
        _fragment('text', ' '),
        _fragment('identifier', 'Foo'),
        _fragment('text', '<'),
        _fragment('genericParameter', 'T'),
        _fragment('text', '>'),
        _fragment('text', ' = '),
        _fragment('typeIdentifier', 'Int', 's:Si'),
      ];
      final symbolgraph = _parseSymbolgraph([
        _typealiasSymbol('s:Foo', 'Foo', fragments),
      ]);
      final result = parseTypealiasDeclaration(
        context,
        symbolgraph.symbols['s:Foo']!,
        symbolgraph,
      );

      expect(result.id, 's:Foo');
      expect(result.name, 'Foo');
      expect(result.typeParams.map((p) => p.name), ['T']);
      expect(result.target.sameAs(intType), isTrue);
    });

    test('parses generic target referring to a generic parameter', () {
      final fragments = [
        _fragment('keyword', 'typealias'),
        _fragment('text', ' '),
        _fragment('identifier', 'Identity'),
        _fragment('text', '<'),
        _fragment('genericParameter', 'T'),
        _fragment('text', '>'),
        _fragment('text', ' = '),
        _fragment('typeIdentifier', 'T'),
      ];
      final symbolgraph = _parseSymbolgraph([
        _typealiasSymbol('s:Identity', 'Identity', fragments),
      ]);
      final result = parseTypealiasDeclaration(
        context,
        symbolgraph.symbols['s:Identity']!,
        symbolgraph,
      );

      expect(result.typeParams.map((p) => p.name), ['T']);
      expect(result.target, isA<GenericType>());
      expect(result.target.swiftType, 'T');
    });

    test('parses where clause constraints and nested generic targets', () {
      final fragments = [
        _fragment('keyword', 'typealias'),
        _fragment('text', ' '),
        _fragment('identifier', 'Foo'),
        _fragment('text', '<'),
        _fragment('genericParameter', 'T'),
        _fragment('text', ', '),
        _fragment('genericParameter', 'U'),
        _fragment('text', '>'),
        _fragment('text', ' = '),
        _fragment('typeIdentifier', 'Array', 's:Sa'),
        _fragment('text', '<'),
        _fragment('typeIdentifier', 'T'),
        _fragment('text', '>'),
        _fragment('keyword', 'where'),
        _fragment('text', ' '),
        _fragment('typeIdentifier', 'T'),
        _fragment('text', ': '),
        _fragment('typeIdentifier', 'Equatable', 's:SQ'),
      ];
      final symbolgraph = _parseSymbolgraph([
        _typealiasSymbol('s:Foo', 'Foo', fragments),
      ]);
      final result = parseTypealiasDeclaration(
        context,
        symbolgraph.symbols['s:Foo']!,
        symbolgraph,
      );

      expect(result.typeParams.map((p) => p.name), ['T', 'U']);
      expect(result.target, isA<DeclaredType>());
      expect(result.target.swiftType, 'Array<T>');
    });

    test('throws on malformed typealias without equals', () {
      final fragments = [
        _fragment('keyword', 'typealias'),
        _fragment('text', ' '),
        _fragment('identifier', 'Broken'),
      ];
      final symbolgraph = _parseSymbolgraph([
        _typealiasSymbol('s:Broken', 'Broken', fragments),
      ]);

      expect(
        () => parseTypealiasDeclaration(
          context,
          symbolgraph.symbols['s:Broken']!,
          symbolgraph,
        ),
        throwsA(isA<Exception>()),
      );
    });

    test('throws on malformed trailing tokens that are not a where clause', () {
      final fragments = [
        _fragment('keyword', 'typealias'),
        _fragment('text', ' '),
        _fragment('identifier', 'Broken'),
        _fragment('text', ' = '),
        _fragment('typeIdentifier', 'Int', 's:Si'),
        _fragment('text', ', '),
      ];
      final symbolgraph = _parseSymbolgraph([
        _typealiasSymbol('s:Broken', 'Broken', fragments),
      ]);

      expect(
        () => parseTypealiasDeclaration(
          context,
          symbolgraph.symbols['s:Broken']!,
          symbolgraph,
        ),
        throwsA(isA<Exception>()),
      );
    });
  });

  group('typealias declarations in parsed and transformed AST', () {
    test(
      'top-level and nested typealiases are exposed, while non-generic alias '
      'usage resolves through the underlying type',
      () {
        final classFragments = [
          _fragment('keyword', 'class'),
          _fragment('text', ' '),
          _fragment('identifier', 'Holder'),
        ];
        final methodFragments = [
          _fragment('keyword', 'func'),
          _fragment('text', ' '),
          _fragment('identifier', 'get'),
          _fragment('text', '('),
          _fragment('text', ')'),
          _fragment('text', ' '),
          _fragment('text', '-> '),
          _fragment('typeIdentifier', 'Int', 's:Si'),
        ];
        final json = {
          'module': {'name': 'TestModule'},
          'symbols': [
            _typealiasSymbol('s:TopAlias', 'TopAlias', [
              _fragment('keyword', 'typealias'),
              _fragment('text', ' '),
              _fragment('identifier', 'TopAlias'),
              _fragment('text', ' = '),
              _fragment('typeIdentifier', 'Int', 's:Si'),
            ]),
            {
              'kind': {'identifier': 'swift.class'},
              'identifier': {'precise': 'c:Holder'},
              'declarationFragments': classFragments,
            },
            _typealiasSymbol('s:Holder:NestedAlias', 'NestedAlias', [
              _fragment('keyword', 'typealias'),
              _fragment('text', ' '),
              _fragment('identifier', 'NestedAlias'),
              _fragment('text', '<'),
              _fragment('genericParameter', 'T'),
              _fragment('text', '>'),
              _fragment('text', ' = '),
              _fragment('typeIdentifier', 'Int', 's:Si'),
            ]),
            {
              'kind': {'identifier': 'swift.method'},
              'identifier': {'precise': 's:Holder:get'},
              'declarationFragments': methodFragments,
              'functionSignature': {
                'returns': [_fragment('typeIdentifier', 'Int', 's:Si')],
              },
            },
          ],
          'relationships': [
            {
              'kind': 'memberOf',
              'source': 's:Holder:NestedAlias',
              'target': 'c:Holder',
            },
            {
              'kind': 'memberOf',
              'source': 's:Holder:get',
              'target': 'c:Holder',
            },
          ],
        };
        final symbolgraph = ParsedSymbolgraph()
          ..merge(
            parseSymbolgraph(
              const FilesInputConfig(files: [], tempModuleName: 'test'),
              Json(jsonDecode(jsonEncode(json))),
            ),
          );
        final declarations = parseDeclarations(context, symbolgraph);

        final topAlias = declarations
            .whereType<TypealiasDeclaration>()
            .singleWhere((d) => d.id == 's:TopAlias');
        expect(topAlias.name, 'TopAlias');
        expect(topAlias.target.sameAs(intType), isTrue);

        final holder = declarations.whereType<ClassDeclaration>().single;
        final nestedAlias = holder.nestedDeclarations
            .whereType<TypealiasDeclaration>()
            .single;
        expect(nestedAlias.id, 's:Holder:NestedAlias');
        expect(nestedAlias.name, 'NestedAlias');
        expect(nestedAlias.nestingParent, same(holder));
        expect(nestedAlias.typeParams.map((p) => p.name), ['T']);
        expect(nestedAlias.target.sameAs(intType), isTrue);

        final transformed = transform(
          context,
          declarations,
          filter: (_) => true,
        );
        expect(transformed.whereType<TypealiasDeclaration>(), isEmpty);
        final wrapper = transformed.whereType<ClassDeclaration>().single;
        expect(wrapper.name, 'HolderWrapper');
        final method = wrapper.methods.single;
        expect(method.name, 'get');
        expect(method.returnType.sameAs(intType), isTrue);
      },
    );
  });
}
