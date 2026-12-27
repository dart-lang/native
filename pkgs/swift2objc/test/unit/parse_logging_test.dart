// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'package:logging/logging.dart';
import 'package:swift2objc/src/ast/ast.dart';
import 'package:swift2objc/src/config.dart';
import 'package:swift2objc/src/context.dart';
import 'package:swift2objc/src/parser/json.dart';
import 'package:swift2objc/src/parser/parser.dart';
import 'package:test/test.dart';

void main() {
  late List<LogRecord> logs;
  late Context context;

  setUp(() {
    logs = [];
    final logger = Logger.detached('parse_logging_test')..level = Level.ALL;
    logger.onRecord.listen(logs.add);
    context = Context(logger);
  });

  List<Declaration> parse(
    List<Map<String, Object?>> symbols, {
    Map<String, String> memberOf = const {},
    InputConfig source = const ModuleInputConfig(module: 'Test'),
  }) {
    final symbolgraph = ParsedSymbolgraph()
      ..merge(
        parseSymbolgraph(
          source,
          Json({
            'symbols': symbols,
            'relationships': [
              for (final MapEntry(key: member, value: parent)
                  in memberOf.entries)
                {'kind': 'memberOf', 'source': member, 'target': parent},
            ],
          }),
        ),
      );
    return parseDeclarations(context, symbolgraph);
  }

  test('Member that fails to parse is only logged once', () {
    final declarations = parse(
      [
        _symbol('Foo', 'swift.class'),
        _symbol('bad', 'swift.unknown'),
        _property('good', type: 'Foo'),
      ],
      memberOf: {'bad': 'Foo', 'good': 'Foo'},
    );

    expect(logs, hasLength(1));
    expect(logs.single.level, Level.SEVERE);
    expect(logs.single.message, contains('swift.unknown'));

    final foo = declarations.single as ClassDeclaration;
    expect(foo.properties.map((p) => p.name), ['good']);
  });

  test('Extension in the built in Foundation input is not logged', () {
    parse(
      [
        _symbol('Foo', 'swift.struct'),
        _property('ext', type: 'Foo', isExtension: true),
      ],
      memberOf: {'ext': 'Foo'},
      source: builtInInputConfig,
    );

    expect(logs, isEmpty);
  });

  group('Obsolete symbol', () {
    test('is skipped without logging', () {
      final declarations = parse(
        [
          _symbol('Foo', 'swift.class'),
          _symbol('Old', 'swift.class', obsolete: true),
          _property('old', type: 'Foo', obsolete: true),
        ],
        memberOf: {'old': 'Foo'},
      );

      expect(logs, isEmpty);
      final foo = declarations.single as ClassDeclaration;
      expect(foo.name, 'Foo');
      expect(foo.properties, isEmpty);
    });

    test('is still logged when used by a symbol that is not obsolete', () {
      parse(
        [
          _symbol('Foo', 'swift.class'),
          _symbol('Old', 'swift.class', obsolete: true),
          _property('usesOld', type: 'Old'),
        ],
        memberOf: {'usesOld': 'Foo'},
      );

      expect(logs, hasLength(1));
      expect(logs.single.level, Level.SEVERE);
      expect(logs.single.message, contains('Symbol is obsolete: Old'));
    });
  });
}

Map<String, Object?> _symbol(
  String name,
  String kind, {
  bool obsolete = false,
}) => {
  'identifier': {'precise': name},
  'names': {'title': name},
  'kind': {'identifier': kind},
  'declarationFragments': [
    {'kind': 'identifier', 'spelling': name},
  ],
  if (obsolete)
    'availability': [
      {
        'domain': 'Swift',
        'obsoleted': {'major': 5, 'minor': 0, 'patch': 0},
      },
    ],
};

Map<String, Object?> _property(
  String name, {
  required String type,
  bool isExtension = false,
  bool obsolete = false,
}) => {
  ..._symbol(name, 'swift.property', obsolete: obsolete),
  'names': {
    'title': name,
    'subHeading': [
      {'kind': 'keyword', 'spelling': 'var'},
      {'kind': 'text', 'spelling': ' '},
      {'kind': 'identifier', 'spelling': name},
      {'kind': 'text', 'spelling': ': '},
      {'kind': 'typeIdentifier', 'spelling': type, 'preciseIdentifier': type},
    ],
  },
  'declarationFragments': [
    {'kind': 'keyword', 'spelling': 'var'},
    {'kind': 'text', 'spelling': ' '},
    {'kind': 'identifier', 'spelling': name},
    {'kind': 'text', 'spelling': ': '},
    {'kind': 'typeIdentifier', 'spelling': type, 'preciseIdentifier': type},
  ],
  if (isExtension) 'swiftExtension': {'extendedModule': 'Foundation'},
};
