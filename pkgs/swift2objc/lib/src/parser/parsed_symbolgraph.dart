// Copyright (c) 2024, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import '../ast/ast.dart';
import '../config.dart';
import 'json.dart';

typedef ParsedSymbolsMap = Map<String, ParsedSymbol>;
typedef ParsedRelationsMap = Map<String, Map<String, ParsedRelation>>;

final class SymbolIdCollisionError extends ArgumentError {
  SymbolIdCollisionError(ParsedSymbol symbol1, ParsedSymbol symbol2)
    : super('''
Two different symbols have the same ID:
${symbol1.json}
${symbol2.json}
''');
}

class ParsedSymbolgraph {
  final ParsedSymbolsMap symbols;
  final ParsedRelationsMap relations;

  ParsedSymbolgraph({ParsedSymbolsMap? symbols, ParsedRelationsMap? relations})
    : symbols = symbols ?? builtInSymbolsMap(),
      relations = relations ?? {};

  /// Merge other into this.
  ///
  /// Throws if there are symbols with the same ID that aren't identical. When
  /// deduping, the existing symbol or relation is always kept.
  void merge(ParsedSymbolgraph other) {
    // Dedupe the symbols by ID. If two symbols with the same ID have different
    // JSON encodings, throw an error.
    for (final MapEntry(key: id, value: symbol) in other.symbols.entries) {
      final old = symbols[id];
      if (old != null) {
        if (old.json.exists && old.json.toString() != symbol.json.toString()) {
          throw SymbolIdCollisionError(old, symbol);
        }
      } else {
        symbols[id] = symbol;
      }
    }

    // Each symbol (and pair of symbols) can have multiple relations, so don't
    // dedupe by ID. Instead dedupe by the json encoding of the relation.
    for (final MapEntry(key: id, value: relationMap)
        in other.relations.entries) {
      final dest = relations[id] ??= {};
      for (final MapEntry(key: json, value: relation) in relationMap.entries) {
        dest[json] = relation;
      }
    }
  }

  Iterable<ParsedSymbol> memberSymbolsOf(String compoundId) sync* {
    final compoundRelations = relations[compoundId]?.values;
    if (compoundRelations == null) return;
    for (final relation in compoundRelations) {
      if (relation.kind != ParsedRelationKind.memberOf ||
          relation.targetId != compoundId) {
        continue;
      }
      final memberSymbol = symbols[relation.sourceId];
      if (memberSymbol != null) {
        yield memberSymbol;
      }
    }
  }

  static ParsedSymbolsMap builtInSymbolsMap() => {
    for (final decl in builtInDeclarations)
      decl.id: ParsedSymbol(source: null, json: Json(null), declaration: decl),
  };
}

class ParsedSymbol {
  final InputConfig? source;
  final Json json;
  List<Declaration> declarations;
  Declaration get primaryDeclaration => declarations.first;

  /// Whether `tryParseDeclaration` has already failed to parse this symbol.
  ///
  /// Members are visited both through their parent and on their own, so this
  /// stops the same failure from being logged twice.
  bool parseFailed = false;

  ParsedSymbol({
    required this.source,
    required this.json,
    Declaration? declaration,
  }) : declarations = declaration != null ? [declaration] : [];
}

class ParsedRelation {
  final InputConfig source;
  final Json json;
  final ParsedRelationKind kind;
  final String sourceId;
  final String targetId;

  ParsedRelation({
    required this.source,
    required this.kind,
    required this.sourceId,
    required this.targetId,
    required this.json,
  });
}

enum ParsedRelationKind {
  memberOf;

  static final _supportedRelationKindsMap = {
    for (final relationKind in ParsedRelationKind.values)
      relationKind.name: relationKind,
  };

  static ParsedRelationKind? fromString(String relationKindString) =>
      _supportedRelationKindsMap[relationKindString];
}
