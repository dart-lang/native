// Copyright (c) 2024, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:convert';

import 'package:logging/logging.dart';
import 'package:swift2objc/src/ast/ast.dart';
import 'package:swift2objc/src/context.dart';
import 'package:swift2objc/src/parser/json.dart';
import 'package:swift2objc/src/parser/parse_type.dart';
import 'package:swift2objc/src/parser/parsed_symbolgraph.dart';
import 'package:swift2objc/src/parser/token_list.dart';
import 'package:test/test.dart';

void main() {
  final context = Context(Logger.root);

  final classFoo = ClassDeclaration(
    id: 'Foo',
    name: 'Foo',
    source: null,
    availability: const [],
  );
  final classBar = ClassDeclaration(
    id: 'Bar',
    name: 'Bar',
    source: null,
    availability: const [],
  );

  final testDecls = <Declaration>[...builtInDeclarations, classFoo, classBar];
  final parsedSymbols = ParsedSymbolgraph(
    symbols: {
      for (final decl in testDecls)
        decl.id: ParsedSymbol(
          source: null,
          json: Json(null),
          declaration: decl,
        ),
    },
  );

  (ReferredType, TokenList) parseJson(String fragmentsJson) => parseType(
    context,
    parsedSymbols,
    TokenList(Json(jsonDecode(fragmentsJson))),
  );

  test('Type identifier', () {
    final fragments = Json(
      jsonDecode('''
      [
        {
          "kind": "typeIdentifier",
          "spelling": "Int",
          "preciseIdentifier": "s:Si"
        }
      ]
      '''),
    );

    final (type, remaining) = parseType(
      context,
      parsedSymbols,
      TokenList(fragments),
    );

    expect(type.sameAs(intType), isTrue);
    expect(remaining.length, 0);
  });

  test('Inout', () {
    final fragments = Json(
      jsonDecode('''
      [
        {
          "kind": "keyword",
          "spelling": "inout"
        },
        {
          "kind": "text",
          "spelling": " "
        },
        {
          "kind": "typeIdentifier",
          "spelling": "Int",
          "preciseIdentifier": "s:Si"
        }
      ]
      '''),
    );

    final (type, remaining) = parseType(
      context,
      parsedSymbols,
      TokenList(fragments),
    );

    expect(type.sameAs(InoutType(intType)), isTrue);
    expect(remaining.length, 0);
  });

  test('Inout non-primitive', () {
    final fragments = Json(
      jsonDecode('''
      [
        {
          "kind": "keyword",
          "spelling": "inout"
        },
        {
          "kind": "text",
          "spelling": " "
        },
        {
          "kind": "typeIdentifier",
          "spelling": "Foo",
          "preciseIdentifier": "Foo"
        }
      ]
      '''),
    );

    final (type, remaining) = parseType(
      context,
      parsedSymbols,
      TokenList(fragments),
    );

    expect(type.sameAs(InoutType(classFoo.asDeclaredType)), isTrue);
    expect(remaining.length, 0);
  });

  test('Borrowing and consuming simple types', () {
    for (final keyword in ['borrowing', 'consuming']) {
      for (final (typeJson, expectedType) in [
        (
          '{"kind": "typeIdentifier", "spelling": "Int", '
              '"preciseIdentifier": "s:Si"}',
          intType,
        ),
        (
          '{"kind": "typeIdentifier", "spelling": "Foo", '
              '"preciseIdentifier": "Foo"}',
          classFoo.asDeclaredType,
        ),
        ('{"kind": "typeIdentifier", "spelling": "Self"}', selfType),
      ]) {
        final fragments = Json(
          jsonDecode('''
          [
            {"kind": "keyword", "spelling": "$keyword"},
            {"kind": "text", "spelling": " "},
            $typeJson
          ]
          '''),
        );

        final (type, remaining) = parseType(
          context,
          parsedSymbols,
          TokenList(fragments),
        );

        expect(type.sameAs(expectedType), isTrue);
        expect(remaining.length, 0);
      }
    }
  });

  test('Borrowing and consuming compound types', () {
    final optionalFragments = Json(
      jsonDecode('''
      [
        {"kind": "keyword", "spelling": "borrowing"},
        {"kind": "text", "spelling": " "},
        {"kind": "typeIdentifier", "spelling": "Foo", "preciseIdentifier": "Foo"},
        {"kind": "text", "spelling": "?"},
        {"kind": "text", "spelling": ","}
      ]
      '''),
    );

    final (optionalType, optionalRemaining) = parseType(
      context,
      parsedSymbols,
      TokenList(optionalFragments),
    );
    expect(optionalType.sameAs(OptionalType(classFoo.asDeclaredType)), isTrue);
    expect(optionalRemaining.length, 1);

    final tupleFragments = Json(
      jsonDecode('''
      [
        {"kind": "keyword", "spelling": "consuming"},
        {"kind": "text", "spelling": " "},
        {"kind": "text", "spelling": "("},
        {"kind": "typeIdentifier", "spelling": "Int", "preciseIdentifier": "s:Si"},
        {"kind": "text", "spelling": ", "},
        {"kind": "typeIdentifier", "spelling": "Foo", "preciseIdentifier": "Foo"},
        {"kind": "text", "spelling": ")"}
      ]
      '''),
    );

    final (tupleType, tupleRemaining) = parseType(
      context,
      parsedSymbols,
      TokenList(tupleFragments),
    );
    expect(
      tupleType.sameAs(
        TupleType([
          TupleElement(type: intType),
          TupleElement(type: classFoo.asDeclaredType),
        ]),
      ),
      isTrue,
    );
    expect(tupleRemaining.length, 0);
  });

  test('Borrowing without separating space token', () {
    final fragments = Json(
      jsonDecode('''
      [
        {"kind": "keyword", "spelling": "borrowing"},
        {"kind": "typeIdentifier", "spelling": "Int", "preciseIdentifier": "s:Si"}
      ]
      '''),
    );

    final (type, remaining) = parseType(
      context,
      parsedSymbols,
      TokenList(fragments),
    );

    expect(type.sameAs(intType), isTrue);
    expect(remaining.length, 0);
  });

  test('Malformed trailing modifier keyword throws Exception', () {
    for (final keyword in ['inout', 'borrowing', 'consuming']) {
      final noSpace = Json(
        jsonDecode('[{"kind": "keyword", "spelling": "$keyword"}]'),
      );
      expect(
        () => parseType(context, parsedSymbols, TokenList(noSpace)),
        throwsA(isA<Exception>()),
      );

      final withSpace = Json(
        jsonDecode(
          '[{"kind": "keyword", "spelling": "$keyword"}, '
          '{"kind": "text", "spelling": " "}]',
        ),
      );
      expect(
        () => parseType(context, parsedSymbols, TokenList(withSpace)),
        throwsA(isA<Exception>()),
      );
    }
  });

  test('Empty tuple', () {
    final fragments = Json(
      jsonDecode('''
      [
        {
          "kind": "text",
          "spelling": "()"
        }
      ]
      '''),
    );

    final (type, remaining) = parseType(
      context,
      parsedSymbols,
      TokenList(fragments),
    );

    expect(type.sameAs(voidType), isTrue);
    expect(remaining.length, 0);
  });

  test('Optional', () {
    final fragments = Json(
      jsonDecode('''
      [
        {
          "kind": "typeIdentifier",
          "spelling": "Int",
          "preciseIdentifier": "s:Si"
        },
        {
          "kind": "text",
          "spelling": "?"
        }
      ]
      '''),
    );

    final (type, remaining) = parseType(
      context,
      parsedSymbols,
      TokenList(fragments),
    );

    expect(type.sameAs(OptionalType(intType)), isTrue);
    expect(remaining.length, 0);
  });

  test('Nested type', () {
    final fragments = Json(
      jsonDecode('''
      [
        {
          "kind": "typeIdentifier",
          "spelling": "Int",
          "preciseIdentifier": "Foo"
        },
        {
          "kind": "text",
          "spelling": "."
        },
        {
          "kind": "typeIdentifier",
          "spelling": "Int",
          "preciseIdentifier": "Bar"
        }
      ]
      '''),
    );

    final (type, remaining) = parseType(
      context,
      parsedSymbols,
      TokenList(fragments),
    );

    expect(type.sameAs(classBar.asDeclaredType), isTrue);
    expect(remaining.length, 0);
  });

  test('Multiple suffixes', () {
    // This test is verifying that we can parse multiple suffix operators in a
    // row. Nested OptionalTypes don't really make sense though. So in future if
    // we start collapsing nested OptionalTypes, change this test to use a
    // different suffix type.
    final fragments = Json(
      jsonDecode('''
      [
        {
          "kind": "typeIdentifier",
          "spelling": "Int",
          "preciseIdentifier": "s:Si"
        },
        {
          "kind": "text",
          "spelling": "?"
        },
        {
          "kind": "text",
          "spelling": "?"
        },
        {
          "kind": "text",
          "spelling": "?"
        }
      ]
      '''),
    );

    final (type, remaining) = parseType(
      context,
      parsedSymbols,
      TokenList(fragments),
    );

    expect(type.sameAs(OptionalType(intType)), isFalse);
    expect(
      type.sameAs(OptionalType(OptionalType(OptionalType(intType)))),
      isTrue,
    );
    expect(remaining.length, 0);
  });

  test('Stop parsing when we find a non-type token', () {
    final fragments = Json(
      jsonDecode('''
      [
        {
          "kind": "typeIdentifier",
          "spelling": "Int",
          "preciseIdentifier": "s:Si"
        },
        {
          "kind": "text",
          "spelling": "?"
        },
        {
          "kind": "text",
          "spelling": ","
        },
        {
          "kind": "typeIdentifier",
          "spelling": "Int",
          "preciseIdentifier": "s:Si"
        }
      ]
      '''),
    );

    final (type, remaining) = parseType(
      context,
      parsedSymbols,
      TokenList(fragments),
    );

    expect(type.sameAs(OptionalType(intType)), isTrue);
    expect(remaining.length, 2);
  });

  test('Labeled and Nested Tuple', () {
    final fragments = Json(
      jsonDecode('''
    [
      {"kind": "text", "spelling": "("},
      {"kind": "text", "spelling": "id"},
      {"kind": "text", "spelling": ": "},
      {"kind": "typeIdentifier", "spelling": "Int", "preciseIdentifier": "s:Si"},
      {"kind": "text", "spelling": ", "},
      {"kind": "text", "spelling": "data"},
      {"kind": "text", "spelling": ": "},
      {"kind": "text", "spelling": "("},
      {"kind": "typeIdentifier", "spelling": "String", "preciseIdentifier": "s:SS"},
      {"kind": "text", "spelling": ", "},
      {"kind": "typeIdentifier", "spelling": "Bool", "preciseIdentifier": "s:Sb"},
      {"kind": "text", "spelling": ")"},
      {"kind": "text", "spelling": ")"}
    ]
    '''),
    );

    final (type, remaining) = parseType(
      context,
      parsedSymbols,
      TokenList(fragments),
    );

    expect(type is TupleType, isTrue);
    final tuple = type as TupleType;

    // Verify first level
    expect(tuple.elements.length, 2);
    expect(tuple.elements[0].label, 'id');
    expect(tuple.elements[1].label, 'data');

    // Verify nesting
    final nestedTuple = tuple.elements[1].type as TupleType;
    expect(nestedTuple.elements.length, 2);
    expect(nestedTuple.elements[0].type.swiftType, 'String');
    expect(remaining.length, 0);
  });
  test('Simple unlabeled tuple', () {
    final fragments = Json(
      jsonDecode('''
    [
      {"kind": "text", "spelling": "("},
      {"kind": "typeIdentifier", "spelling": "Int", "preciseIdentifier": "s:Si"},
      {"kind": "text", "spelling": ", "},
      {"kind": "typeIdentifier", "spelling": "String", "preciseIdentifier": "s:SS"},
      {"kind": "text", "spelling": ")"}
    ]
  '''),
    );

    final (type, remaining) = parseType(
      context,
      parsedSymbols,
      TokenList(fragments),
    );

    expect(type is TupleType, isTrue);
    final tuple = type as TupleType;
    expect(tuple.elements.length, 2);
    expect(tuple.elements[0].label, isNull);
    expect(tuple.elements[1].label, isNull);
    expect(tuple.elements[0].type.swiftType, 'Int');
    expect(tuple.elements[1].type.swiftType, 'String');
    expect(remaining.length, 0);
  });

  test('Empty tuple (Void)', () {
    final fragments = Json(
      jsonDecode('''
    [
      {"kind": "text", "spelling": "("},
      {"kind": "text", "spelling": ")"}
    ]
  '''),
    );

    final (type, remaining) = parseType(
      context,
      parsedSymbols,
      TokenList(fragments),
    );

    expect(type, voidType);
    expect(remaining.length, 0);
  });

  group('Existential, opaque, and composition types', () {
    test('any and some prefixes erase to the underlying type', () {
      for (final keyword in ['any', 'some']) {
        final (type, remaining) = parseJson('''
        [
          {"kind": "keyword", "spelling": "$keyword"},
          {"kind": "text", "spelling": " "},
          {"kind": "typeIdentifier", "spelling": "Foo", "preciseIdentifier": "Foo"}
        ]
        ''');

        expect(type.sameAs(classFoo.asDeclaredType), isTrue);
        expect(remaining.length, 0);
      }
    });

    test('any and some prefixes without a space token', () {
      for (final keyword in ['any', 'some']) {
        final (type, remaining) = parseJson('''
        [
          {"kind": "keyword", "spelling": "$keyword"},
          {"kind": "typeIdentifier", "spelling": "Foo", "preciseIdentifier": "Foo"}
        ]
        ''');

        expect(type.sameAs(classFoo.asDeclaredType), isTrue);
        expect(remaining.length, 0);
      }
    });

    test('protocol composition erases to its first component', () {
      final (type, remaining) = parseJson('''
      [
        {"kind": "keyword", "spelling": "any"},
        {"kind": "text", "spelling": " "},
        {"kind": "typeIdentifier", "spelling": "Foo", "preciseIdentifier": "Foo"},
        {"kind": "text", "spelling": " & "},
        {"kind": "typeIdentifier", "spelling": "Bar", "preciseIdentifier": "Bar"}
      ]
      ''');

      expect(type.sameAs(classFoo.asDeclaredType), isTrue);
      expect(remaining.length, 0);
    });

    test('composition with multiple components', () {
      final (type, remaining) = parseJson('''
      [
        {"kind": "typeIdentifier", "spelling": "Foo", "preciseIdentifier": "Foo"},
        {"kind": "text", "spelling": " & "},
        {"kind": "typeIdentifier", "spelling": "Bar", "preciseIdentifier": "Bar"},
        {"kind": "text", "spelling": " & "},
        {"kind": "typeIdentifier", "spelling": "Foo", "preciseIdentifier": "Foo"}
      ]
      ''');

      expect(type.sameAs(classFoo.asDeclaredType), isTrue);
      expect(remaining.length, 0);
    });

    test('optionals on qualified and composed types', () {
      for (final json in [
        '''
        [
          {"kind": "keyword", "spelling": "any"},
          {"kind": "text", "spelling": " "},
          {"kind": "typeIdentifier", "spelling": "Foo", "preciseIdentifier": "Foo"},
          {"kind": "text", "spelling": "?"}
        ]
        ''',
        '''
        [
          {"kind": "text", "spelling": "("},
          {"kind": "keyword", "spelling": "any"},
          {"kind": "text", "spelling": " "},
          {"kind": "typeIdentifier", "spelling": "Foo", "preciseIdentifier": "Foo"},
          {"kind": "text", "spelling": " & "},
          {"kind": "typeIdentifier", "spelling": "Bar", "preciseIdentifier": "Bar"},
          {"kind": "text", "spelling": ")"},
          {"kind": "text", "spelling": "?"}
        ]
        ''',
        '''
        [
          {"kind": "typeIdentifier", "spelling": "Foo", "preciseIdentifier": "Foo"},
          {"kind": "text", "spelling": " & "},
          {"kind": "typeIdentifier", "spelling": "Bar", "preciseIdentifier": "Bar"},
          {"kind": "text", "spelling": "?"}
        ]
        ''',
      ]) {
        final (type, remaining) = parseJson(json);
        expect(type.sameAs(OptionalType(classFoo.asDeclaredType)), isTrue);
        expect(remaining.length, 0);
      }
    });

    test('nested generic arguments', () {
      final (type, remaining) = parseJson('''
      [
        {"kind": "typeIdentifier", "spelling": "Array", "preciseIdentifier": "s:Sa"},
        {"kind": "text", "spelling": "<"},
        {"kind": "keyword", "spelling": "any"},
        {"kind": "text", "spelling": " "},
        {"kind": "typeIdentifier", "spelling": "Foo", "preciseIdentifier": "Foo"},
        {"kind": "text", "spelling": " & "},
        {"kind": "typeIdentifier", "spelling": "Bar", "preciseIdentifier": "Bar"},
        {"kind": "text", "spelling": ">"}
      ]
      ''');

      expect(type is DeclaredType, isTrue);
      final declared = type as DeclaredType;
      expect(declared.id, 's:Sa');
      expect(declared.typeParams.length, 1);
      expect(
        declared.typeParams.single.sameAs(classFoo.asDeclaredType),
        isTrue,
      );
      expect(declared.swiftType, 'Array<Foo>');
      expect(remaining.length, 0);
    });

    test('qualifiers with inout, borrowing, and consuming', () {
      final (inoutType, inoutRemaining) = parseJson('''
      [
        {"kind": "keyword", "spelling": "inout"},
        {"kind": "text", "spelling": " "},
        {"kind": "keyword", "spelling": "any"},
        {"kind": "text", "spelling": " "},
        {"kind": "typeIdentifier", "spelling": "Foo", "preciseIdentifier": "Foo"},
        {"kind": "text", "spelling": " & "},
        {"kind": "typeIdentifier", "spelling": "Bar", "preciseIdentifier": "Bar"}
      ]
      ''');
      expect(inoutType.sameAs(InoutType(classFoo.asDeclaredType)), isTrue);
      expect(inoutRemaining.length, 0);

      for (final keyword in ['borrowing', 'consuming']) {
        final (type, remaining) = parseJson('''
        [
          {"kind": "keyword", "spelling": "$keyword"},
          {"kind": "text", "spelling": " "},
          {"kind": "keyword", "spelling": "some"},
          {"kind": "text", "spelling": " "},
          {"kind": "typeIdentifier", "spelling": "Foo", "preciseIdentifier": "Foo"}
        ]
        ''');
        expect(type.sameAs(classFoo.asDeclaredType), isTrue);
        expect(remaining.length, 0);
      }
    });

    test('malformed qualified and composed types throw', () {
      for (final json in [
        '[{"kind": "keyword", "spelling": "any"}]',
        '[{"kind": "keyword", "spelling": "some"}, '
            '{"kind": "text", "spelling": " "}]',
        '[{"kind": "typeIdentifier", "spelling": "Foo", '
            '"preciseIdentifier": "Foo"}, {"kind": "text", "spelling": " & "}]',
        '[{"kind": "typeIdentifier", "spelling": "Foo", '
            '"preciseIdentifier": "Foo"}, '
            '{"kind": "text", "spelling": " & "}, '
            '{"kind": "typeIdentifier", "spelling": "Bar", '
            '"preciseIdentifier": "Bar"}, '
            '{"kind": "text", "spelling": " & "}]',
        '[{"kind": "keyword", "spelling": "any"}, '
            '{"kind": "text", "spelling": " "}, '
            '{"kind": "text", "spelling": "&"}]',
        '[{"kind": "typeIdentifier", "spelling": "Foo", '
            '"preciseIdentifier": "Foo"}, '
            '{"kind": "text", "spelling": " & )"}]',
      ]) {
        expect(() => parseJson(json), throwsA(isA<Exception>()), reason: json);
      }
    });

    test('trailing non-type token stops parsing', () {
      final (type, remaining) = parseJson('''
      [
        {"kind": "keyword", "spelling": "any"},
        {"kind": "text", "spelling": " "},
        {"kind": "typeIdentifier", "spelling": "Foo", "preciseIdentifier": "Foo"},
        {"kind": "text", "spelling": ","}
      ]
      ''');

      expect(type.sameAs(classFoo.asDeclaredType), isTrue);
      expect(remaining.length, 1);
    });

    test('unaffected plain types still parse', () {
      final (plain, plainRemaining) = parseJson('''
      [{"kind": "typeIdentifier", "spelling": "Int", "preciseIdentifier": "s:Si"}]
      ''');
      expect(plain.sameAs(intType), isTrue);
      expect(plainRemaining.length, 0);

      final (optional, optionalRemaining) = parseJson('''
      [
        {"kind": "typeIdentifier", "spelling": "Foo", "preciseIdentifier": "Foo"},
        {"kind": "text", "spelling": "?"}
      ]
      ''');
      expect(optional.sameAs(OptionalType(classFoo.asDeclaredType)), isTrue);
      expect(optionalRemaining.length, 0);
    });
  });
}
