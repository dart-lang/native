// Copyright (c) 2024, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import '../ast/ast.dart';
import '../context.dart';
import 'json.dart';
import 'parse_declarations.dart';
import 'parse_type.dart';
import 'parsed_symbolgraph.dart';
import 'token_list.dart';
import 'utils.dart';

GlobalFunctionDeclaration parseGlobalFunctionDeclaration(
  Context context,
  ParsedSymbol symbol,
  ParsedSymbolgraph symbolgraph,
) {
  final info = parseFunctionInfo(
    context,
    symbol.json['declarationFragments'],
    symbolgraph,
  );
  return GlobalFunctionDeclaration(
    id: parseSymbolId(symbol.json),
    name: parseSymbolName(symbol.json),
    source: symbol.source,
    availability: parseAvailability(symbol.json),
    returnType: _parseFunctionReturnType(context, symbol.json, symbolgraph),
    params: info.params,
    throws: info.throws,
    async: info.async,
  );
}

MethodDeclaration parseMethodDeclaration(
  Context context,
  ParsedSymbol symbol,
  ParsedSymbolgraph symbolgraph, {
  bool isStatic = false,
  bool isOperator = false,
}) {
  final info = parseFunctionInfo(
    context,
    symbol.json['declarationFragments'],
    symbolgraph,
    isOperator: isOperator,
  );
  return MethodDeclaration(
    id: parseSymbolId(symbol.json),
    name: parseSymbolName(symbol.json),
    source: symbol.source,
    lineNumber: parseLineNumber(symbol.json),
    availability: parseAvailability(symbol.json),
    returnType: _parseFunctionReturnType(context, symbol.json, symbolgraph),
    params: info.params,
    hasObjCAnnotation: parseSymbolHasObjcAnnotation(symbol.json),
    isStatic: isStatic,
    throws: info.throws,
    async: info.async,
    mutating: info.mutating,
    isOperator: isOperator,
    isExtensionMember: isExtensionMember(symbol.json),
  );
}

typedef ParsedFunctionInfo = ({
  List<Parameter> params,
  bool throws,
  bool async,
  bool mutating,
});

ParsedFunctionInfo parseFunctionInfo(
  Context context,
  Json declarationFragments,
  ParsedSymbolgraph symbolgraph, {
  bool isEnumCase = false,
  bool isOperator = false,
}) {
  // `declarationFragments` describes each part of the function declaration,
  // things like the `func` keyword, brackets, spaces, etc.
  // For the most part, We only care about the parameter fragments and
  // annotations here, and they always appear in this order:
  // [
  //   ..., '(',
  //   externalParam, ' ', internalParam, ': ', type..., ', '
  //   externalParam, ': ', type..., ', '
  //   externalParam, ' ', internalParam, ': ', type..., ')'
  //   annotations..., '->', returnType...
  // ]
  // Note: `internalParam` may or may not exist.
  //
  // The following loop attempts to extract parameters from this flat array
  // while making sure the parameter fragments have the expected order.

  final parameters = <Parameter>[];
  final malformedInitializerException = Exception(
    'Malformed parameter list at ${declarationFragments.path}: '
    '$declarationFragments',
  );

  var tokens = TokenList(declarationFragments);

  String? maybeConsume(String kind) {
    if (tokens.isEmpty) return null;
    final spelling = getSpellingForKind(tokens[0], kind);
    if (spelling != null) tokens = tokens.slice(1);
    return spelling;
  }

  final prefixAnnotations = <String>{};
  String? declarationName;

  while (true) {
    final keyword = maybeConsume('keyword');
    if (keyword != null) {
      if (keyword == 'func' || keyword == 'init' || keyword == 'case') {
        if (keyword == 'func' && isOperator) {
          final ws1 = maybeConsume('text');
          final op = maybeConsume('identifier');
          final ws2 = maybeConsume('text');

          if (ws1 == null || op == null || ws2 == null) {
            throw malformedInitializerException;
          }
          declarationName = op;
        } else {
          declarationName = keyword;
        }
        break;
      } else {
        prefixAnnotations.add(keyword);
      }
    } else {
      if (maybeConsume('text') != '') {
        throw malformedInitializerException;
      }
    }
  }

  final openParen = tokens.indexWhere((tok) => matchFragment(tok, 'text', '('));
  if (openParen != -1) {
    if (declarationName == 'func') {
      final nameIdx = tokens
          .slice(0, openParen)
          .indexWhere((tok) => tok['kind'].get<String?>() == 'identifier');
      if (nameIdx != -1) {
        declarationName = tokens[nameIdx]['spelling'].get<String?>();
      }
    }
    tokens = tokens.slice(openParen + 1);

    // Parse parameters until we find a ')'.
    if (maybeConsume('text') == ')') {
      // Empty param list.
    } else {
      while (true) {
        final externalParam = maybeConsume('externalParam');
        String? internalParam;
        if (externalParam != null) {
          var sep = maybeConsume('text');
          if (sep == '') {
            internalParam = maybeConsume('internalParam');
            if (internalParam == null) {
              throw malformedInitializerException;
            }
            sep = maybeConsume('text');
          }

          if (sep != ':') {
            throw malformedInitializerException;
          }
        } else if (isOperator) {
          internalParam = maybeConsume('internalParam');
          if (internalParam == null) {
            throw malformedInitializerException;
          }
          if (maybeConsume('text') != ':') {
            throw malformedInitializerException;
          }
        } else if (!isEnumCase) {
          // Enum cases are allowed to omit both param names. Other param lists
          // must at least specify the external name.
          throw malformedInitializerException;
        }
        final (type, remainingTokens) = parseType(context, symbolgraph, tokens);
        tokens = remainingTokens;

        final end = maybeConsume('text');
        if (end == '...') {
          final afterVariadic = maybeConsume('text');
          if (afterVariadic != ')' && afterVariadic != ',') {
            throw malformedInitializerException;
          }
          final paramLabel =
              internalParam ?? (externalParam == '_' ? null : externalParam);
          final declLabel = declarationName ?? 'declaration';
          final paramSuffix = (paramLabel == null || paramLabel.isEmpty)
              ? ''
              : " '$paramLabel'";
          throw UnsupportedSymbolException(
            'Skipping $declLabel: variadic parameter$paramSuffix '
            '(${type.swiftType}...) is not supported yet. Swift cannot '
            'forward an array to a variadic parameter, and @objc does not '
            'allow variadic parameters.',
            isWarning: true,
          );
        }

        parameters.add(
          Parameter(
            name: isOperator ? (internalParam ?? '') : (externalParam ?? ''),
            internalName: isOperator ? null : internalParam,
            type: type,
          ),
        );

        if (end == ')') break;
        if (end != ',') {
          throw malformedInitializerException;
        }
      }
    }
  }

  // Parse annotations until we run out. The annotations are keywords separated
  // by whitespace tokens.
  final annotations = <String>{};
  while (true) {
    final keyword = maybeConsume('keyword');
    if (keyword == null) {
      if (maybeConsume('text') != '') break;
    } else {
      annotations.add(keyword);
    }
  }

  return (
    params: parameters,
    throws: annotations.contains('throws'),
    async: annotations.contains('async'),
    mutating: prefixAnnotations.contains('mutating'),
  );
}

ReferredType _parseFunctionReturnType(
  Context context,
  Json symbolJson,
  ParsedSymbolgraph symbolgraph,
) {
  final returnJson = TokenList(symbolJson['functionSignature']['returns']);
  final (returnType, unparsed) = parseType(context, symbolgraph, returnJson);
  assert(unparsed.isEmpty, '$returnJson\n\n$returnType\n\n$unparsed\n');
  return returnType;
}
