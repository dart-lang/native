// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import '../ast/ast.dart';
import '../config.dart';
import '../context.dart';
import 'parse_compound.dart';
import 'parse_function.dart';
import 'parsed_symbolgraph.dart';
import 'utils.dart';

List<Declaration> parseEnumDeclaration(
  Context context,
  ParsedSymbol symbol,
  ParsedSymbolgraph symbolgraph,
) {
  return parseCompoundDeclaration(
    context,
    symbol,
    symbolgraph,
    ({
      required String id,
      required String name,
      required InputConfig? source,
      required List<AvailabilityInfo> availability,
    }) => EnumDeclaration(
      id: id,
      name: name,
      source: source,
      availability: availability,
      cases: [],
      hasCases: _hasEnumCases(id, symbolgraph),
      properties: [],
      methods: [],
      initializers: [],
      nestedDeclarations: [],
    ),
    onExcessMembers: (enumDecl, excessMembers) {
      enumDecl.cases.addAll(
        excessMembers.removeWhereType<EnumCaseDeclaration>(),
      );
      assert(enumDecl.hasCases || enumDecl.cases.isEmpty);
    },
  );
}

bool _hasEnumCases(String id, ParsedSymbolgraph symbolgraph) => symbolgraph
    .memberSymbolsOf(id)
    .any(
      (memberSymbol) =>
          memberSymbol.declarations.any((d) => d is EnumCaseDeclaration) ||
          tryParseSymbolKind(memberSymbol.json) == enumCaseSymbolKind,
    );

EnumCaseDeclaration parseEnumCaseDeclaration(
  Context context,
  ParsedSymbol symbol,
  ParsedSymbolgraph symbolgraph,
) {
  return EnumCaseDeclaration(
    id: parseSymbolId(symbol.json),
    name: parseSymbolName(symbol.json),
    source: symbol.source,
    availability: parseAvailability(symbol.json),
    params:
        parseFunctionInfo(
              context,
              symbol.json['declarationFragments'],
              symbolgraph,
              isEnumCase: true,
            ).params
            .map((param) => EnumCaseParam(name: param.name, type: param.type))
            .toList(),
  );
}
