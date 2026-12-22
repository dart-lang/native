// Copyright (c) 2025, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import '../ast/ast.dart';
import '../context.dart';
import 'json.dart';
import 'parse_type.dart';
import 'parsed_symbolgraph.dart';
import 'token_list.dart';
import 'utils.dart';

final _identifierPattern = RegExp(r'^[A-Za-z_][A-Za-z0-9_]*');

TypealiasDeclaration parseTypealiasDeclaration(
  Context context,
  ParsedSymbol symbol,
  ParsedSymbolgraph symbolgraph,
) {
  final id = parseSymbolId(symbol.json);
  final name = parseSymbolName(symbol.json);
  final availability = parseAvailability(symbol.json);
  final declarationFragments = symbol.json['declarationFragments'];

  final malformedException = Exception(
    'Malformed typealias at ${declarationFragments.path}: '
    '$declarationFragments',
  );

  final tokens = TokenList(declarationFragments);
  final equals = tokens.indexWhere((tok) => matchFragment(tok, 'text', '='));
  if (equals == -1) throw malformedException;

  final typeParams = _parseTypeParams(tokens, equals, id, malformedException);

  final afterEquals = tokens.slice(equals + 1);
  var targetEnd = afterEquals.length;
  for (var i = 0; i < afterEquals.length; ++i) {
    if (_isWhereToken(afterEquals[i])) {
      targetEnd = i;
      break;
    }
  }

  // Generic parameter constraints (both `where` clauses and inline constraints)
  // are accepted and skipped. Only the parameter names are recorded in the AST.
  final targetTokens = afterEquals.slice(0, targetEnd);
  final (target, remaining) = parseType(
    context,
    symbolgraph,
    targetTokens,
    genericTypes: {for (final param in typeParams) param.name: param},
  );
  if (remaining.isNotEmpty) throw malformedException;

  return TypealiasDeclaration(
    id: id,
    name: name,
    source: symbol.source,
    availability: availability,
    target: target,
    typeParams: typeParams,
  );
}

List<GenericType> _parseTypeParams(
  TokenList tokens,
  int equals,
  String aliasId,
  Exception malformedException,
) {
  final prefix = tokens.slice(0, equals);
  final open = prefix.indexWhere((tok) => matchFragment(tok, 'text', '<'));
  if (open == -1) return const [];

  final typeParams = <GenericType>[];
  var segment = <Json>[];
  var angleDepth = 0;
  var parenDepth = 0;
  var closed = false;

  void addSegment(List<Json> segment) {
    for (final token in segment) {
      final kind = token['kind'].get<String>();
      final spelling = getSpellingForKind(token, kind)?.trim();
      if (spelling == null || spelling.isEmpty) continue;
      if (kind == 'keyword' && spelling == 'each') continue;
      final match = _identifierPattern.firstMatch(spelling);
      if (match == null) continue;
      final paramName = match.group(0)!;
      typeParams.add(GenericType(id: '$aliasId.$paramName', name: paramName));
      return;
    }
    throw malformedException;
  }

  for (var i = open + 1; i < prefix.length; ++i) {
    final token = prefix[i];
    final text = getSpellingForKind(token, 'text');
    if (text == '<') {
      ++angleDepth;
      segment.add(token);
    } else if (text == '>') {
      if (angleDepth == 0) {
        addSegment(segment);
        closed = true;
        break;
      }
      --angleDepth;
      segment.add(token);
    } else if (text == '(') {
      ++parenDepth;
      segment.add(token);
    } else if (text == ')') {
      --parenDepth;
      segment.add(token);
    } else if (text == ',' && angleDepth == 0 && parenDepth == 0) {
      addSegment(segment);
      segment = <Json>[];
    } else {
      segment.add(token);
    }
  }

  if (!closed) throw malformedException;
  return typeParams;
}

bool _isWhereToken(Json token) {
  final keyword = getSpellingForKind(token, 'keyword');
  if (keyword == 'where') return true;
  final text = getSpellingForKind(token, 'text')?.trim();
  return text == 'where' || (text?.startsWith('where ') ?? false);
}
