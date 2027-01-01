// Copyright (c) 2024, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:convert';

import 'package:logging/logging.dart';
import 'package:swift2objc/src/ast/ast.dart';
import 'package:swift2objc/src/context.dart';
import 'package:swift2objc/src/parser/json.dart';
import 'package:swift2objc/src/parser/parse_declarations.dart';
import 'package:swift2objc/src/parser/parse_function.dart';
import 'package:swift2objc/src/parser/parsed_symbolgraph.dart';
import 'package:test/test.dart';

void main() {
  final context = Context(Logger.root);
  final parsedSymbols = {
    for (final decl in builtInDeclarations)
      decl.id: ParsedSymbol(source: null, json: Json(null), declaration: decl),
  };
  final emptySymbolgraph = ParsedSymbolgraph(symbols: parsedSymbols);

  void expectEqualParams(
    List<Parameter> actualParams,
    List<Parameter> expectedParams,
  ) {
    expect(actualParams.length, expectedParams.length);

    for (var i = 0; i < actualParams.length; i++) {
      final actualParam = actualParams[i];
      final expectedParam = expectedParams[i];

      expect(actualParam.name, expectedParam.name);
      expect(actualParam.internalName, expectedParam.internalName);
      expect(actualParam.type.sameAs(expectedParam.type), isTrue);
    }
  }

  group('Function Valid json', () {
    test('Two params with one internal name', () {
      final json = Json(
        jsonDecode('''
        [
          { "kind": "keyword", "spelling": "init" },
          { "kind": "text", "spelling": "(" },
          { "kind": "externalParam", "spelling": "outerLabel" },
          { "kind": "text", "spelling": " " },
          { "kind": "internalParam", "spelling": "internalLabel" },
          { "kind": "text", "spelling": ": " },
          {
            "kind": "typeIdentifier",
            "spelling": "Int",
            "preciseIdentifier": "s:Si"
          },
          { "kind": "text", "spelling": ", " },
          { "kind": "externalParam", "spelling": "singleLabel" },
          { "kind": "text", "spelling": ": " },
          {
            "kind": "typeIdentifier",
            "spelling": "Int",
            "preciseIdentifier": "s:Si"
          },
          { "kind": "text", "spelling": ")" }
        ]
        '''),
      );

      final info = parseFunctionInfo(context, json, emptySymbolgraph);

      final expectedParams = [
        Parameter(
          name: 'outerLabel',
          internalName: 'internalLabel',
          type: intType,
        ),
        Parameter(name: 'singleLabel', type: intType),
      ];

      expectEqualParams(info.params, expectedParams);
      expect(info.throws, isFalse);
      expect(info.async, isFalse);
    });

    test('Three params with some optional', () {
      final json = Json(
        jsonDecode('''
        [
          { "kind": "keyword", "spelling": "init" },
          { "kind": "text", "spelling": "(" },
          { "kind": "externalParam", "spelling": "label1" },
          { "kind": "text", "spelling": " " },
          { "kind": "internalParam", "spelling": "param1" },
          { "kind": "text", "spelling": ": " },
          {
              "kind": "typeIdentifier",
              "spelling": "Int",
              "preciseIdentifier": "s:Si"
          },
          { "kind": "text", "spelling": "?, " },
          { "kind": "externalParam", "spelling": "label2" },
          { "kind": "text", "spelling": ": " },
          {
              "kind": "typeIdentifier",
              "spelling": "Int",
              "preciseIdentifier": "s:Si"
          },
          { "kind": "text", "spelling": ", " },
          { "kind": "externalParam", "spelling": "label3" },
          { "kind": "text", "spelling": " " },
          { "kind": "internalParam", "spelling": "param3" },
          { "kind": "text", "spelling": ": " },
          {
              "kind": "typeIdentifier",
              "spelling": "Int",
              "preciseIdentifier": "s:Si"
          },
          { "kind": "text", "spelling": "?)" }
        ]
        '''),
      );

      final info = parseFunctionInfo(context, json, emptySymbolgraph);

      final expectedParams = [
        Parameter(
          name: 'label1',
          internalName: 'param1',
          type: OptionalType(intType),
        ),
        Parameter(name: 'label2', type: intType),
        Parameter(
          name: 'label3',
          internalName: 'param3',
          type: OptionalType(intType),
        ),
      ];

      expectEqualParams(info.params, expectedParams);
      expect(info.throws, isFalse);
      expect(info.async, isFalse);
    });

    test('One param', () {
      final json = Json(
        jsonDecode('''
        [
          { "kind": "keyword", "spelling": "init" },
          { "kind": "text", "spelling": "(" },
          { "kind": "externalParam", "spelling": "parameter" },
          { "kind": "text", "spelling": ": " },
          {
            "kind": "typeIdentifier",
            "spelling": "Int",
            "preciseIdentifier": "s:Si"
          },
          { "kind": "text", "spelling": ")" }
        ]
        '''),
      );

      final info = parseFunctionInfo(context, json, emptySymbolgraph);

      final expectedParams = [Parameter(name: 'parameter', type: intType)];

      expectEqualParams(info.params, expectedParams);
      expect(info.throws, isFalse);
      expect(info.async, isFalse);
    });

    test('No params', () {
      final json = Json(
        jsonDecode('''
        [
          { "kind": "keyword", "spelling": "init" },
          { "kind": "text", "spelling": "()" }
        ]
        '''),
      );

      final info = parseFunctionInfo(context, json, emptySymbolgraph);

      expectEqualParams(info.params, []);
      expect(info.throws, isFalse);
      expect(info.async, isFalse);
    });

    test('Function with return type', () {
      // parseFunctionInfo doesn't parse the return type, but it should be able
      // to cope with one.
      final json = Json(
        jsonDecode('''
        [
          { "kind": "keyword", "spelling": "func" },
          { "kind": "text", "spelling": " " },
          { "kind": "identifier", "spelling": "foo" },
          { "kind": "text", "spelling": "(" },
          { "kind": "externalParam", "spelling": "parameter" },
          { "kind": "text", "spelling": ": " },
          {
            "kind": "typeIdentifier",
            "spelling": "Int",
            "preciseIdentifier": "s:Si"
          },
          { "kind": "text", "spelling": ") -> " },
          {
            "kind": "typeIdentifier",
            "spelling": "Int",
            "preciseIdentifier": "s:Si"
          }
        ]
        '''),
      );

      final info = parseFunctionInfo(context, json, emptySymbolgraph);

      final expectedParams = [Parameter(name: 'parameter', type: intType)];

      expectEqualParams(info.params, expectedParams);
      expect(info.throws, isFalse);
      expect(info.async, isFalse);
    });

    test('Function with no params with return type', () {
      final json = Json(
        jsonDecode('''
        [
          { "kind": "keyword", "spelling": "func" },
          { "kind": "text", "spelling": " " },
          { "kind": "identifier", "spelling": "foo" },
          { "kind": "text", "spelling": "() -> " },
          {
            "kind": "typeIdentifier",
            "spelling": "Int",
            "preciseIdentifier": "s:Si"
          }
        ]
        '''),
      );

      final info = parseFunctionInfo(context, json, emptySymbolgraph);

      expectEqualParams(info.params, []);
      expect(info.throws, isFalse);
      expect(info.async, isFalse);
    });

    test('Function with no params and no return type', () {
      final json = Json(
        jsonDecode('''
        [
          { "kind": "keyword", "spelling": "func" },
          { "kind": "text", "spelling": " " },
          { "kind": "identifier", "spelling": "foo" },
          { "kind": "text", "spelling": "()" }
        ]
        '''),
      );

      final info = parseFunctionInfo(context, json, emptySymbolgraph);

      expectEqualParams(info.params, []);
      expect(info.throws, isFalse);
      expect(info.async, isFalse);
    });

    test('Function with return type that throws', () {
      final json = Json(
        jsonDecode('''
        [
          { "kind": "keyword", "spelling": "func" },
          { "kind": "text", "spelling": " " },
          { "kind": "identifier", "spelling": "foo" },
          { "kind": "text", "spelling": "(" },
          { "kind": "externalParam", "spelling": "parameter" },
          { "kind": "text", "spelling": ": " },
          {
            "kind": "typeIdentifier",
            "spelling": "Int",
            "preciseIdentifier": "s:Si"
          },
          { "kind": "text", "spelling": ") " },
          { "kind": "keyword", "spelling": "throws" },
          { "kind": "text", "spelling": " -> " },
          {
            "kind": "typeIdentifier",
            "spelling": "Int",
            "preciseIdentifier": "s:Si"
          }
        ]
        '''),
      );

      final info = parseFunctionInfo(context, json, emptySymbolgraph);

      final expectedParams = [Parameter(name: 'parameter', type: intType)];

      expectEqualParams(info.params, expectedParams);
      expect(info.throws, isTrue);
      expect(info.async, isFalse);
    });

    test('Function with no return type that throws', () {
      final json = Json(
        jsonDecode('''
        [
          { "kind": "keyword", "spelling": "func" },
          { "kind": "text", "spelling": " " },
          { "kind": "identifier", "spelling": "foo" },
          { "kind": "text", "spelling": "(" },
          { "kind": "externalParam", "spelling": "parameter" },
          { "kind": "text", "spelling": ": " },
          {
            "kind": "typeIdentifier",
            "spelling": "Int",
            "preciseIdentifier": "s:Si"
          },
          { "kind": "text", "spelling": ") " },
          { "kind": "keyword", "spelling": "throws" }
        ]
        '''),
      );

      final info = parseFunctionInfo(context, json, emptySymbolgraph);

      final expectedParams = [Parameter(name: 'parameter', type: intType)];

      expectEqualParams(info.params, expectedParams);
      expect(info.throws, isTrue);
      expect(info.async, isFalse);
    });

    test('Function with no params that throws', () {
      final json = Json(
        jsonDecode('''
        [
          { "kind": "keyword", "spelling": "func" },
          { "kind": "text", "spelling": " " },
          { "kind": "identifier", "spelling": "foo" },
          { "kind": "text", "spelling": "() " },
          { "kind": "keyword", "spelling": "throws" }
        ]
        '''),
      );

      final info = parseFunctionInfo(context, json, emptySymbolgraph);

      expectEqualParams(info.params, []);
      expect(info.throws, isTrue);
      expect(info.async, isFalse);
    });

    test('Function with async annotation', () {
      final json = Json(
        jsonDecode('''
        [
          { "kind": "keyword", "spelling": "func" },
          { "kind": "text", "spelling": " " },
          { "kind": "identifier", "spelling": "foo" },
          { "kind": "text", "spelling": "(" },
          { "kind": "externalParam", "spelling": "parameter" },
          { "kind": "text", "spelling": ": " },
          {
            "kind": "typeIdentifier",
            "spelling": "Int",
            "preciseIdentifier": "s:Si"
          },
          { "kind": "text", "spelling": ") " },
          { "kind": "keyword", "spelling": "async" },
          { "kind": "text", "spelling": " -> " },
          {
            "kind": "typeIdentifier",
            "spelling": "Int",
            "preciseIdentifier": "s:Si"
          }
        ]
        '''),
      );

      final info = parseFunctionInfo(context, json, emptySymbolgraph);

      final expectedParams = [Parameter(name: 'parameter', type: intType)];

      expectEqualParams(info.params, expectedParams);
      expect(info.throws, isFalse);
      expect(info.async, isTrue);
    });

    test('Function with async and throws annotations', () {
      final json = Json(
        jsonDecode('''
        [
          { "kind": "keyword", "spelling": "func" },
          { "kind": "text", "spelling": " " },
          { "kind": "identifier", "spelling": "foo" },
          { "kind": "text", "spelling": "(" },
          { "kind": "externalParam", "spelling": "parameter" },
          { "kind": "text", "spelling": ": " },
          {
            "kind": "typeIdentifier",
            "spelling": "Int",
            "preciseIdentifier": "s:Si"
          },
          { "kind": "text", "spelling": ") " },
          { "kind": "keyword", "spelling": "async" },
          { "kind": "text", "spelling": " " },
          { "kind": "keyword", "spelling": "throws" },
          { "kind": "text", "spelling": " -> " },
          {
            "kind": "typeIdentifier",
            "spelling": "Int",
            "preciseIdentifier": "s:Si"
          }
        ]
        '''),
      );

      final info = parseFunctionInfo(context, json, emptySymbolgraph);

      final expectedParams = [Parameter(name: 'parameter', type: intType)];

      expectEqualParams(info.params, expectedParams);
      expect(info.throws, isTrue);
      expect(info.async, isTrue);
    });

    test('Mutating Function that throws', () {
      final json = Json(
        jsonDecode('''
        [
                {
                    "kind": "keyword",
                    "spelling": "mutating"
                },
                {
                    "kind": "text",
                    "spelling": " "
                },
                {
                    "kind": "keyword",
                    "spelling": "func"
                },
                {
                    "kind": "text",
                    "spelling": " "
                },
                {
                    "kind": "identifier",
                    "spelling": "moveBy"
                },
                {
                    "kind": "text",
                    "spelling": "("
                },
                {
                    "kind": "externalParam",
                    "spelling": "x"
                },
                {
                    "kind": "text",
                    "spelling": " "
                },
                {
                    "kind": "internalParam",
                    "spelling": "deltaX"
                },
                {
                    "kind": "text",
                    "spelling": ": "
                },
                {
                    "kind": "typeIdentifier",
                    "spelling": "Double",
                    "preciseIdentifier": "s:Sd"
                },
                {
                    "kind": "text",
                    "spelling": ", "
                },
                {
                    "kind": "externalParam",
                    "spelling": "y"
                },
                {
                    "kind": "text",
                    "spelling": " "
                },
                {
                    "kind": "internalParam",
                    "spelling": "deltaY"
                },
                {
                    "kind": "text",
                    "spelling": ": "
                },
                {
                    "kind": "typeIdentifier",
                    "spelling": "Double",
                    "preciseIdentifier": "s:Sd"
                },
                {
                    "kind": "text",
                    "spelling": ") "
                },
                {
                    "kind": "keyword",
                    "spelling": "throws"
                }
            ]
        '''),
      );

      final info = parseFunctionInfo(context, json, emptySymbolgraph);

      expect(info.throws, isTrue);
      expect(info.mutating, isTrue);
    });
  });

  group('Invalid json', () {
    test('Parameter with no outer label', () {
      final json = Json(
        jsonDecode('''
        [
          { "kind": "keyword", "spelling": "init" },
          { "kind": "text", "spelling": "(" },
          { "kind": "internalParam", "spelling": "internalLabel" },
          { "kind": "text", "spelling": ": " },
          {
            "kind": "typeIdentifier",
            "spelling": "Int",
            "preciseIdentifier": "s:Si"
          },
          { "kind": "text", "spelling": ")" }
        ]
        '''),
      );

      expect(
        () => parseFunctionInfo(context, json, emptySymbolgraph),
        throwsA(isA<Exception>()),
      );
    });

    test('Parameter with no type', () {
      final json = Json(
        jsonDecode('''
        [
          { "kind": "keyword", "spelling": "init" },
          { "kind": "text", "spelling": "(" },
          { "kind": "externalParam", "spelling": "outerLabel" },
          { "kind": "text", "spelling": " " },
          { "kind": "internalParam", "spelling": "internalLabel" },
          { "kind": "text", "spelling": ")" }
        ]
        '''),
      );

      expect(
        () => parseFunctionInfo(context, json, emptySymbolgraph),
        throwsA(isA<Exception>()),
      );
    });

    test('Parameter with just a type (no label)', () {
      final json = Json(
        jsonDecode('''
        [
          { "kind": "keyword", "spelling": "init" },
          { "kind": "text", "spelling": "(" },
          { "kind": "text", "spelling": ": " },
          {
            "kind": "typeIdentifier",
            "spelling": "Int",
            "preciseIdentifier": "s:Si"
          },
          { "kind": "text", "spelling": ")" }
        ]
        '''),
      );

      expect(
        () => parseFunctionInfo(context, json, emptySymbolgraph),
        throwsA(isA<Exception>()),
      );
    });
  });

  group('Operator functions', () {
    test('Operator with two params (internalParam only)', () {
      final json = Json(
        jsonDecode('''
        [
          { "kind": "keyword", "spelling": "static" },
          { "kind": "text", "spelling": " " },
          { "kind": "keyword", "spelling": "func" },
          { "kind": "text", "spelling": " " },
          { "kind": "identifier", "spelling": "+" },
          { "kind": "text", "spelling": " " },
          { "kind": "text", "spelling": "(" },
          { "kind": "internalParam", "spelling": "lhs" },
          { "kind": "text", "spelling": ": " },
          {
            "kind": "typeIdentifier",
            "spelling": "Int",
            "preciseIdentifier": "s:Si"
          },
          { "kind": "text", "spelling": ", " },
          { "kind": "internalParam", "spelling": "rhs" },
          { "kind": "text", "spelling": ": " },
          {
            "kind": "typeIdentifier",
            "spelling": "Int",
            "preciseIdentifier": "s:Si"
          },
          { "kind": "text", "spelling": ") -> " },
          {
            "kind": "typeIdentifier",
            "spelling": "Int",
            "preciseIdentifier": "s:Si"
          }
        ]
        '''),
      );

      final info = parseFunctionInfo(
        context,
        json,
        emptySymbolgraph,
        isOperator: true,
      );

      final expectedParams = [
        Parameter(name: 'lhs', type: intType),
        Parameter(name: 'rhs', type: intType),
      ];

      expectEqualParams(info.params, expectedParams);
      expect(info.throws, isFalse);
      expect(info.async, isFalse);
    });

    test('Custom operator ***', () {
      final json = Json(
        jsonDecode('''
        [
          { "kind": "keyword", "spelling": "static" },
          { "kind": "text", "spelling": " " },
          { "kind": "keyword", "spelling": "func" },
          { "kind": "text", "spelling": " " },
          { "kind": "identifier", "spelling": "***" },
          { "kind": "text", "spelling": " " },
          { "kind": "text", "spelling": "(" },
          { "kind": "internalParam", "spelling": "lhs" },
          { "kind": "text", "spelling": ": " },
          {
            "kind": "typeIdentifier",
            "spelling": "Double",
            "preciseIdentifier": "s:Sd"
          },
          { "kind": "text", "spelling": ", " },
          { "kind": "internalParam", "spelling": "rhs" },
          { "kind": "text", "spelling": ": " },
          {
            "kind": "typeIdentifier",
            "spelling": "Double",
            "preciseIdentifier": "s:Sd"
          },
          { "kind": "text", "spelling": ") -> " },
          {
            "kind": "typeIdentifier",
            "spelling": "Double",
            "preciseIdentifier": "s:Sd"
          }
        ]
        '''),
      );

      final info = parseFunctionInfo(
        context,
        json,
        emptySymbolgraph,
        isOperator: true,
      );

      final expectedParams = [
        Parameter(name: 'lhs', type: doubleType),
        Parameter(name: 'rhs', type: doubleType),
      ];

      expectEqualParams(info.params, expectedParams);
      expect(info.throws, isFalse);
      expect(info.async, isFalse);
    });

    test('Operator parameters should have no internalName', () {
      final json = Json(
        jsonDecode('''
        [
          { "kind": "keyword", "spelling": "static" },
          { "kind": "text", "spelling": " " },
          { "kind": "keyword", "spelling": "func" },
          { "kind": "text", "spelling": " " },
          { "kind": "identifier", "spelling": "==" },
          { "kind": "text", "spelling": " " },
          { "kind": "text", "spelling": "(" },
          { "kind": "internalParam", "spelling": "lhs" },
          { "kind": "text", "spelling": ": " },
          {
            "kind": "typeIdentifier",
            "spelling": "Int",
            "preciseIdentifier": "s:Si"
          },
          { "kind": "text", "spelling": ", " },
          { "kind": "internalParam", "spelling": "rhs" },
          { "kind": "text", "spelling": ": " },
          {
            "kind": "typeIdentifier",
            "spelling": "Int",
            "preciseIdentifier": "s:Si"
          },
          { "kind": "text", "spelling": ") -> " },
          {
            "kind": "typeIdentifier",
            "spelling": "Bool",
            "preciseIdentifier": "s:Sb"
          }
        ]
        '''),
      );

      final info = parseFunctionInfo(
        context,
        json,
        emptySymbolgraph,
        isOperator: true,
      );

      expect(info.params[0].name, equals('lhs'));
      expect(info.params[0].internalName, isNull);
      expect(info.params[1].name, equals('rhs'));
      expect(info.params[1].internalName, isNull);
    });

    test('Operator with borrowing and consuming parameters', () {
      final json = Json(
        jsonDecode('''
        [
          { "kind": "keyword", "spelling": "static" },
          { "kind": "text", "spelling": " " },
          { "kind": "keyword", "spelling": "func" },
          { "kind": "text", "spelling": " " },
          { "kind": "identifier", "spelling": "!=" },
          { "kind": "text", "spelling": " " },
          { "kind": "text", "spelling": "(" },
          { "kind": "internalParam", "spelling": "lhs" },
          { "kind": "text", "spelling": ": " },
          { "kind": "keyword", "spelling": "borrowing" },
          { "kind": "text", "spelling": " " },
          { "kind": "typeIdentifier", "spelling": "Self" },
          { "kind": "text", "spelling": ", " },
          { "kind": "internalParam", "spelling": "rhs" },
          { "kind": "text", "spelling": ": " },
          { "kind": "keyword", "spelling": "consuming" },
          { "kind": "text", "spelling": " " },
          { "kind": "typeIdentifier", "spelling": "Self" },
          { "kind": "text", "spelling": ") -> " },
          {
            "kind": "typeIdentifier",
            "spelling": "Bool",
            "preciseIdentifier": "s:Sb"
          }
        ]
        '''),
      );

      final info = parseFunctionInfo(
        context,
        json,
        emptySymbolgraph,
        isOperator: true,
      );

      final expectedParams = [
        Parameter(name: 'lhs', type: selfType),
        Parameter(name: 'rhs', type: selfType),
      ];

      expectEqualParams(info.params, expectedParams);
      expect(info.throws, isFalse);
      expect(info.async, isFalse);
    });
  });

  group('Variadic parameters', () {
    Matcher isVariadicWarning({
      required String declName,
      String? paramName,
      required String typeName,
    }) {
      return isA<UnsupportedSymbolException>()
          .having((e) => e.isWarning, 'isWarning', isTrue)
          .having(
            (e) => e.message,
            'message',
            allOf([
              contains('Skipping $declName:'),
              if (paramName != null) contains("'$paramName'"),
              contains('($typeName...)'),
              contains('array'),
              contains('@objc'),
            ]),
          );
    }

    test('Global function arithmeticMean throws warning', () {
      final json = Json(
        jsonDecode('''
        [
          { "kind": "keyword", "spelling": "func" },
          { "kind": "text", "spelling": " " },
          { "kind": "identifier", "spelling": "arithmeticMean" },
          { "kind": "text", "spelling": "(" },
          { "kind": "externalParam", "spelling": "_" },
          { "kind": "text", "spelling": " " },
          { "kind": "internalParam", "spelling": "numbers" },
          { "kind": "text", "spelling": ": " },
          {
            "kind": "typeIdentifier",
            "spelling": "Double",
            "preciseIdentifier": "s:Sd"
          },
          { "kind": "text", "spelling": "...) -> " },
          {
            "kind": "typeIdentifier",
            "spelling": "Double",
            "preciseIdentifier": "s:Sd"
          }
        ]
        '''),
      );

      expect(
        () => parseFunctionInfo(context, json, emptySymbolgraph),
        throwsA(
          isVariadicWarning(
            declName: 'arithmeticMean',
            paramName: 'numbers',
            typeName: 'Double',
          ),
        ),
      );
    });

    test('Variadic param followed by another param throws warning', () {
      final json = Json(
        jsonDecode('''
        [
          { "kind": "keyword", "spelling": "func" },
          { "kind": "text", "spelling": " " },
          { "kind": "identifier", "spelling": "multiVariadic" },
          { "kind": "text", "spelling": "(" },
          { "kind": "externalParam", "spelling": "_" },
          { "kind": "text", "spelling": " " },
          { "kind": "internalParam", "spelling": "a" },
          { "kind": "text", "spelling": ": " },
          {
            "kind": "typeIdentifier",
            "spelling": "Int",
            "preciseIdentifier": "s:Si"
          },
          { "kind": "text", "spelling": "..., " },
          { "kind": "externalParam", "spelling": "second" },
          { "kind": "text", "spelling": " " },
          { "kind": "internalParam", "spelling": "b" },
          { "kind": "text", "spelling": ": " },
          {
            "kind": "typeIdentifier",
            "spelling": "String",
            "preciseIdentifier": "s:SS"
          },
          { "kind": "text", "spelling": "...) -> " },
          {
            "kind": "typeIdentifier",
            "spelling": "Int",
            "preciseIdentifier": "s:Si"
          }
        ]
        '''),
      );

      expect(
        () => parseFunctionInfo(context, json, emptySymbolgraph),
        throwsA(
          isVariadicWarning(
            declName: 'multiVariadic',
            paramName: 'a',
            typeName: 'Int',
          ),
        ),
      );
    });

    test('Optional variadic parameter throws warning', () {
      final json = Json(
        jsonDecode('''
        [
          { "kind": "keyword", "spelling": "func" },
          { "kind": "text", "spelling": " " },
          { "kind": "identifier", "spelling": "withOptional" },
          { "kind": "text", "spelling": "(" },
          { "kind": "externalParam", "spelling": "_" },
          { "kind": "text", "spelling": " " },
          { "kind": "internalParam", "spelling": "items" },
          { "kind": "text", "spelling": ": " },
          {
            "kind": "typeIdentifier",
            "spelling": "Int",
            "preciseIdentifier": "s:Si"
          },
          { "kind": "text", "spelling": "?...) -> " },
          {
            "kind": "typeIdentifier",
            "spelling": "Int",
            "preciseIdentifier": "s:Si"
          }
        ]
        '''),
      );

      expect(
        () => parseFunctionInfo(context, json, emptySymbolgraph),
        throwsA(
          isVariadicWarning(
            declName: 'withOptional',
            paramName: 'items',
            typeName: 'Int?',
          ),
        ),
      );
    });

    test('Tuple variadic parameter throws warning', () {
      final json = Json(
        jsonDecode('''
        [
          { "kind": "keyword", "spelling": "func" },
          { "kind": "text", "spelling": " " },
          { "kind": "identifier", "spelling": "withTuple" },
          { "kind": "text", "spelling": "(" },
          { "kind": "externalParam", "spelling": "_" },
          { "kind": "text", "spelling": " " },
          { "kind": "internalParam", "spelling": "pairs" },
          { "kind": "text", "spelling": ": " },
          { "kind": "text", "spelling": "(" },
          {
            "kind": "typeIdentifier",
            "spelling": "Int",
            "preciseIdentifier": "s:Si"
          },
          { "kind": "text", "spelling": ", " },
          {
            "kind": "typeIdentifier",
            "spelling": "String",
            "preciseIdentifier": "s:SS"
          },
          { "kind": "text", "spelling": ")...) -> " },
          {
            "kind": "typeIdentifier",
            "spelling": "Int",
            "preciseIdentifier": "s:Si"
          }
        ]
        '''),
      );

      expect(
        () => parseFunctionInfo(context, json, emptySymbolgraph),
        throwsA(
          isVariadicWarning(
            declName: 'withTuple',
            paramName: 'pairs',
            typeName: '(Int, String)',
          ),
        ),
      );
    });

    test('Initializer and failable initializer throw warning', () {
      final initJson = Json(
        jsonDecode('''
        [
          { "kind": "keyword", "spelling": "init" },
          { "kind": "text", "spelling": "(" },
          { "kind": "externalParam", "spelling": "values" },
          { "kind": "text", "spelling": ": " },
          {
            "kind": "typeIdentifier",
            "spelling": "Double",
            "preciseIdentifier": "s:Sd"
          },
          { "kind": "text", "spelling": "...)" }
        ]
        '''),
      );
      final failableInitJson = Json(
        jsonDecode('''
        [
          { "kind": "keyword", "spelling": "init" },
          { "kind": "text", "spelling": "?(" },
          { "kind": "externalParam", "spelling": "maybe" },
          { "kind": "text", "spelling": " " },
          { "kind": "internalParam", "spelling": "values" },
          { "kind": "text", "spelling": ": " },
          {
            "kind": "typeIdentifier",
            "spelling": "Double",
            "preciseIdentifier": "s:Sd"
          },
          { "kind": "text", "spelling": "...)" }
        ]
        '''),
      );

      for (final json in [initJson, failableInitJson]) {
        expect(
          () => parseFunctionInfo(context, json, emptySymbolgraph),
          throwsA(
            isVariadicWarning(
              declName: 'init',
              paramName: 'values',
              typeName: 'Double',
            ),
          ),
        );
      }
    });

    test('Generic variadic function extracts function name', () {
      final symbolgraph = ParsedSymbolgraph(
        symbols: {
          ...parsedSymbols,
          'T': ParsedSymbol(
            source: null,
            json: Json(null),
            declaration: ClassDeclaration(
              id: 'T',
              name: 'T',
              source: null,
              availability: const [],
            ),
          ),
        },
      );
      final json = Json(
        jsonDecode('''
        [
          { "kind": "keyword", "spelling": "func" },
          { "kind": "text", "spelling": " " },
          { "kind": "identifier", "spelling": "withGeneric" },
          { "kind": "text", "spelling": "<" },
          { "kind": "genericParameter", "spelling": "T" },
          { "kind": "text", "spelling": ">(" },
          { "kind": "externalParam", "spelling": "_" },
          { "kind": "text", "spelling": " " },
          { "kind": "internalParam", "spelling": "items" },
          { "kind": "text", "spelling": ": " },
          {
            "kind": "typeIdentifier",
            "spelling": "T",
            "preciseIdentifier": "T"
          },
          { "kind": "text", "spelling": "...) -> " },
          {
            "kind": "typeIdentifier",
            "spelling": "Int",
            "preciseIdentifier": "s:Si"
          }
        ]
        '''),
      );
      expect(
        () => parseFunctionInfo(context, json, symbolgraph),
        throwsA(
          isVariadicWarning(
            declName: 'withGeneric',
            paramName: 'items',
            typeName: 'T',
          ),
        ),
      );
    });

    test('Malformed token after ellipsis throws non-warning Exception', () {
      final truncated = Json(
        jsonDecode('''
        [
          { "kind": "keyword", "spelling": "func" },
          { "kind": "text", "spelling": " " },
          { "kind": "identifier", "spelling": "broken" },
          { "kind": "text", "spelling": "(" },
          { "kind": "externalParam", "spelling": "_" },
          { "kind": "text", "spelling": " " },
          { "kind": "internalParam", "spelling": "items" },
          { "kind": "text", "spelling": ": " },
          {
            "kind": "typeIdentifier",
            "spelling": "Int",
            "preciseIdentifier": "s:Si"
          },
          { "kind": "text", "spelling": "..." }
        ]
        '''),
      );
      final trailingGarbage = Json(
        jsonDecode('''
        [
          { "kind": "keyword", "spelling": "func" },
          { "kind": "text", "spelling": " " },
          { "kind": "identifier", "spelling": "broken" },
          { "kind": "text", "spelling": "(" },
          { "kind": "externalParam", "spelling": "_" },
          { "kind": "text", "spelling": " " },
          { "kind": "internalParam", "spelling": "items" },
          { "kind": "text", "spelling": ": " },
          {
            "kind": "typeIdentifier",
            "spelling": "Int",
            "preciseIdentifier": "s:Si"
          },
          { "kind": "text", "spelling": "...foo" }
        ]
        '''),
      );

      for (final json in [truncated, trailingGarbage]) {
        expect(
          () => parseFunctionInfo(context, json, emptySymbolgraph),
          throwsA(
            allOf(isA<Exception>(), isNot(isA<UnsupportedSymbolException>())),
          ),
        );
      }
    });

    test('tryParseDeclaration skips variadic function with WARNING log', () {
      final records = <LogRecord>[];
      final logger = Logger.detached('variadic_test')..level = Level.ALL;
      logger.onRecord.listen(records.add);
      final localContext = Context(logger);

      final symbolJson = Json(
        jsonDecode('''
        {
          "kind": { "identifier": "swift.func" },
          "identifier": { "precise": "s:test14arithmeticMean" },
          "declarationFragments": [
            { "kind": "keyword", "spelling": "func" },
            { "kind": "text", "spelling": " " },
            { "kind": "identifier", "spelling": "arithmeticMean" },
            { "kind": "text", "spelling": "(" },
            { "kind": "externalParam", "spelling": "_" },
            { "kind": "text", "spelling": " " },
            { "kind": "internalParam", "spelling": "numbers" },
            { "kind": "text", "spelling": ": " },
            {
              "kind": "typeIdentifier",
              "spelling": "Double",
              "preciseIdentifier": "s:Sd"
            },
            { "kind": "text", "spelling": "...) -> " },
            {
              "kind": "typeIdentifier",
              "spelling": "Double",
              "preciseIdentifier": "s:Sd"
            }
          ],
          "functionSignature": {
            "returns": [
              {
                "kind": "typeIdentifier",
                "spelling": "Double",
                "preciseIdentifier": "s:Sd"
              }
            ]
          }
        }
        '''),
      );
      final symbol = ParsedSymbol(source: null, json: symbolJson);

      final result = tryParseDeclaration(
        localContext,
        symbol,
        emptySymbolgraph,
      );
      expect(result, isEmpty);
      expect(records.where((r) => r.level >= Level.SEVERE), isEmpty);
      expect(records.where((r) => r.level == Level.WARNING), hasLength(1));
      expect(
        records.single.message,
        contains("Skipping arithmeticMean: variadic parameter 'numbers'"),
      );
    });
  });
}
