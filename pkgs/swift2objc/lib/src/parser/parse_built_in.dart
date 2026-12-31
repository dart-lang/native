// Copyright (c) 2025, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import '../ast/ast.dart';
import '../config.dart';
import 'parsed_symbolgraph.dart';
import 'utils.dart';

BuiltInDeclaration? tryParseBuiltInDeclaration(ParsedSymbol parsedSymbol) {
  if (parsedSymbol.source != builtInInputConfig) return null;
  final id = parseSymbolId(parsedSymbol.json);
  if (!id.startsWith('c:objc(cs)')) return null;
  return BuiltInDeclaration(id: id, name: parseSymbolName(parsedSymbol.json));
}
