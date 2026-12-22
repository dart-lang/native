// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:convert';

import 'package:logging/logging.dart';
import 'package:swift2objc/src/ast/ast.dart';
import 'package:swift2objc/src/context.dart';
import 'package:swift2objc/src/generator/generator.dart';
import 'package:swift2objc/src/parser/json.dart';
import 'package:swift2objc/src/parser/parse_type.dart';
import 'package:swift2objc/src/parser/parsed_symbolgraph.dart';
import 'package:swift2objc/src/parser/token_list.dart';
import 'package:swift2objc/src/transformer/transformer.dart';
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
  final parsedSymbols = ParsedSymbolgraph(
    symbols: {
      for (final decl in <Declaration>[
        ...builtInDeclarations,
        classFoo,
        classBar,
      ])
        decl.id: ParsedSymbol(
          source: null,
          json: Json(null),
          declaration: decl,
        ),
    },
  );

  ReferredType parse(String fragmentsJson) => parseType(
    context,
    parsedSymbols,
    TokenList(Json(jsonDecode(fragmentsJson))),
  ).$1;

  test('parsed qualified, composed, and generic types lower to wrappers', () {
    final anyFoo = parse('''
    [
      {"kind": "keyword", "spelling": "any"},
      {"kind": "text", "spelling": " "},
      {"kind": "typeIdentifier", "spelling": "Foo", "preciseIdentifier": "Foo"}
    ]
    ''');
    final someFoo = parse('''
    [
      {"kind": "keyword", "spelling": "some"},
      {"kind": "text", "spelling": " "},
      {"kind": "typeIdentifier", "spelling": "Foo", "preciseIdentifier": "Foo"}
    ]
    ''');
    final composed = parse('''
    [
      {"kind": "keyword", "spelling": "any"},
      {"kind": "text", "spelling": " "},
      {"kind": "typeIdentifier", "spelling": "Foo", "preciseIdentifier": "Foo"},
      {"kind": "text", "spelling": " & "},
      {"kind": "typeIdentifier", "spelling": "Bar", "preciseIdentifier": "Bar"}
    ]
    ''');
    final arrayAnyFoo = parse('''
    [
      {"kind": "typeIdentifier", "spelling": "Array", "preciseIdentifier": "s:Sa"},
      {"kind": "text", "spelling": "<"},
      {"kind": "keyword", "spelling": "any"},
      {"kind": "text", "spelling": " "},
      {"kind": "typeIdentifier", "spelling": "Foo", "preciseIdentifier": "Foo"},
      {"kind": "text", "spelling": ">"}
    ]
    ''');

    final host = ClassDeclaration(
      id: 'Host',
      name: 'Host',
      source: null,
      availability: const [],
      properties: [
        PropertyDeclaration(
          id: 'Host::optionalComposed',
          name: 'optionalComposed',
          source: null,
          availability: const [],
          type: OptionalType(composed),
          hasSetter: true,
        ),
      ],
      methods: [
        MethodDeclaration(
          id: 'Host::accept',
          name: 'accept',
          source: null,
          availability: const [],
          returnType: someFoo,
          params: [Parameter(name: 'value', type: anyFoo)],
        ),
        MethodDeclaration(
          id: 'Host::compose',
          name: 'compose',
          source: null,
          availability: const [],
          returnType: composed,
          params: [Parameter(name: 'value', type: composed)],
        ),
        MethodDeclaration(
          id: 'Host::array',
          name: 'array',
          source: null,
          availability: const [],
          returnType: arrayAnyFoo,
          params: [Parameter(name: 'value', type: arrayAnyFoo)],
        ),
      ],
    );

    final transformed = transform(context, [
      host,
      classFoo,
      classBar,
    ], filter: (_) => true);
    final output = generate(transformed, preamble: '// Test preamble');

    expect(output, contains('@objc public class HostWrapper: NSObject {'));
    expect(output, contains('@objc public class FooWrapper: NSObject {'));
    expect(
      output,
      contains('@objc public func accept(value: FooWrapper) -> FooWrapper {'),
    );
    expect(
      output,
      contains('@objc public func compose(value: FooWrapper) -> FooWrapper {'),
    );
    expect(
      output,
      contains('@objc public var optionalComposed: FooWrapper? {'),
    );
    expect(output, contains('Array<Foo>'));
    expect(output, isNot(contains(' any ')));
    expect(output, isNot(contains(' some ')));
    expect(output, isNot(contains(' & ')));
  });
}
