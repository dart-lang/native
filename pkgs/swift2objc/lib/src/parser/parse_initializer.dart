// Copyright (c) 2025, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import '../ast/ast.dart';
import '../context.dart';
import 'json.dart';
import 'parse_function.dart';
import 'parsed_symbolgraph.dart';
import 'token_list.dart';
import 'utils.dart';

InitializerDeclaration parseInitializerDeclaration(
  Context context,
  ParsedSymbol symbol,
  ParsedSymbolgraph symbolgraph,
) {
  final id = parseSymbolId(symbol.json);

  // Initializers don't have `functionSignature` field in symbolgraph like
  // methods do, so we have our only option is to use `declarationFragments`.
  final declarationFragments = symbol.json['declarationFragments'];

  // All initializers should start with an `init` keyword.
  if (!matchFragment(declarationFragments[0], 'keyword', 'init')) {
    throw Exception('Invalid initializer at ${declarationFragments.path}: $id');
  }

  final info = parseFunctionInfo(context, declarationFragments, symbolgraph);

  return InitializerDeclaration(
    id: id,
    source: symbol.source,
    lineNumber: parseLineNumber(symbol.json),
    availability: parseAvailability(symbol.json),
    params: info.params,
    hasObjCAnnotation: parseSymbolHasObjcAnnotation(symbol.json),
    isOverriding: parseIsOverriding(symbol.json),
    isFailable: parseIsFailableInit(id, declarationFragments),
    throws: info.throws,
    async: info.async,
    isExtensionMember: isExtensionMember(symbol.json),
  );
}

bool parseIsFailableInit(String id, Json declarationFragments) {
  // `init?(`, `init!(`, and the 0-arg `init?()` and `init!()`.
  final token = TokenList(declarationFragments)[1];
  return matchFragment(token, 'text', '?') || matchFragment(token, 'text', '!');
}
