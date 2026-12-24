// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'package:logging/logging.dart';
import 'package:swift2objc/src/ast/ast.dart';
import 'package:swift2objc/src/config.dart';
import 'package:swift2objc/src/context.dart';
import 'package:swift2objc/src/parser/json.dart';
import 'package:swift2objc/src/parser/parse_declarations.dart';
import 'package:swift2objc/src/parser/parsed_symbolgraph.dart';
import 'package:test/test.dart';

void main() {
  // The declaration fragments below are what `swiftc -emit-symbol-graph`
  // (Swift 6.4) prints for these declarations.
  const source = FilesInputConfig(files: []);

  (List<Declaration>, List<LogRecord>) parse(Map<String, Object> symbolJson) {
    final logger = Logger.detached('unsupported_symbols_test')
      ..level = Level.ALL;
    final logs = <LogRecord>[];
    logger.onRecord.listen(logs.add);
    final symbol = ParsedSymbol(source: source, json: Json(symbolJson));
    final symbolgraph = ParsedSymbolgraph(
      symbols: {...ParsedSymbolgraph.builtInSymbolsMap(), 's:symbol': symbol},
    );
    return (parseDeclarations(Context(logger), symbolgraph), logs);
  }

  Map<String, String> token(String kind, String spelling, [String? id]) => {
    'kind': kind,
    'spelling': spelling,
    'preciseIdentifier': ?id,
  };

  test('Macros are skipped without a warning', () {
    // @freestanding(expression) public macro answer() -> Int
    final (declarations, logs) = parse({
      'kind': {'identifier': 'swift.macro', 'displayName': 'Macro'},
      'identifier': {'precise': 's:symbol'},
      'names': {'title': 'answer()'},
      'declarationFragments': [
        token('attribute', '@freestanding'),
        token('text', '(expression) '),
        token('keyword', 'macro'),
        token('text', ' '),
        token('identifier', 'answer'),
        token('text', '() -> '),
        token('typeIdentifier', 'Int', 's:Si'),
      ],
    });

    expect(declarations, isEmpty);
    expect(logs.where((log) => log.level > Level.FINE), isEmpty);
  });

  test('Parameter packs are skipped with a clear warning', () {
    // public func makeAll<each T>(_ value: repeat each T) -> Int
    final pack = [
      token('keyword', 'repeat'),
      token('text', ' '),
      token('keyword', 'each'),
      token('text', ' '),
      token('typeIdentifier', 'T'),
    ];
    final returns = [token('typeIdentifier', 'Int', 's:Si')];
    final (declarations, logs) = parse({
      'kind': {'identifier': 'swift.func', 'displayName': 'Function'},
      'identifier': {'precise': 's:symbol'},
      'names': {'title': 'makeAll(_:)'},
      'functionSignature': {
        'parameters': [
          {
            'name': 'value',
            'declarationFragments': [
              token('identifier', 'value'),
              token('text', ': '),
              ...pack,
            ],
          },
        ],
        'returns': returns,
      },
      'declarationFragments': [
        token('keyword', 'func'),
        token('text', ' '),
        token('identifier', 'makeAll'),
        token('text', '<each '),
        token('genericParameter', 'T'),
        token('text', '>('),
        token('externalParam', '_'),
        token('text', ' '),
        token('internalParam', 'value'),
        token('text', ': '),
        ...pack,
        token('text', ') -> '),
        ...returns,
      ],
    });

    expect(declarations, isEmpty);
    expect(logs, hasLength(1));
    expect(logs.single.level, Level.WARNING);
    expect(logs.single.message, contains('Parameter packs'));
  });
}
