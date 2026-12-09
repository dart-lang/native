// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'package:logging/logging.dart';
import 'package:swift2objc/src/ast/_core/shared/referred_type.dart';
import 'package:swift2objc/src/ast/declarations/built_in/built_in_declaration.dart';
import 'package:swift2objc/src/config.dart';
import 'package:swift2objc/src/context.dart';
import 'package:swift2objc/src/parser/_core/json.dart';
import 'package:swift2objc/src/parser/_core/parsed_symbolgraph.dart';
import 'package:swift2objc/src/parser/_core/token_list.dart';
import 'package:swift2objc/src/parser/parsers/parse_type.dart';
import 'package:test/test.dart';

void main() {
  group('parseType resolves built-in Foundation USRs', () {
    final context = Context(Logger.root);

    const foundationTypes = {
      'c:objc(cs)NSString': 'NSString',
      'c:objc(cs)NSData': 'NSData',
      'c:objc(cs)NSURLSession': 'URLSession',
      'c:objc(cs)NSBundle': 'Bundle',
      'c:objc(cs)NSDate': 'NSDate',
      'c:objc(cs)NSNumber': 'NSNumber',
      'c:objc(cs)NSDictionary': 'NSDictionary',
      'c:objc(cs)NSAttributedString': 'NSAttributedString',
      'c:objc(cs)NSError': 'NSError',
    };

    for (final MapEntry(key: usr, value: expectedName)
        in foundationTypes.entries) {
      test(usr, () {
        final fragments = Json([
          {
            'kind': 'typeIdentifier',
            'spelling': expectedName,
            'preciseIdentifier': usr,
          },
        ]);

        final (type, remaining) = parseType(
          context,
          ParsedSymbolgraph(),
          TokenList(fragments),
        );

        expect(type, isA<DeclaredType>());
        final declared = type as DeclaredType;
        expect(declared.declaration, isA<BuiltInDeclaration>());
        expect(declared.declaration.id, usr);
        expect(declared.declaration.name, expectedName);
        expect(remaining.length, 0);
      });
    }
  });

  test('ParsedSymbolgraph.merge deduplicates built-in Foundation symbols', () {
    const nsStringUsr = 'c:objc(cs)NSString';
    final symbolgraph = ParsedSymbolgraph();
    final initialSymbolCount = symbolgraph.symbols.length;

    const externalSource = ModuleInputConfig(module: 'Foundation');
    final incoming = ParsedSymbolgraph(
      symbols: {
        nsStringUsr: ParsedSymbol(
          source: externalSource,
          json: Json({
            'identifier': {'precise': nsStringUsr},
            'kind': {'identifier': 'swift.class'},
            'names': {'title': 'NSString'},
          }),
        ),
      },
    );

    symbolgraph.merge(incoming);

    expect(symbolgraph.symbols, hasLength(initialSymbolCount));
    final merged = symbolgraph.symbols[nsStringUsr];
    expect(merged, isNotNull);
    expect(merged!.source, isNull);
    expect(merged.primaryDeclaration, isA<BuiltInDeclaration>());
    expect(merged.primaryDeclaration.id, nsStringUsr);
  });
}
