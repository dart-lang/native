// Copyright (c) 2024, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import '../ast/ast.dart';
import '../context.dart';
import 'json.dart';
import 'parse_declarations.dart';
import 'parsed_symbolgraph.dart';
import 'token_list.dart';

/// Parse a type from a list of Json fragments.
///
/// Returns the parsed type, and a Json slice of the remaining fragments that
/// weren't part of the type.
(ReferredType, TokenList) parseType(
  Context context,
  ParsedSymbolgraph symbolgraph,
  TokenList fragments,
) {
  var (type, suffix) = _parsePrefixTypeExpression(
    context,
    symbolgraph,
    fragments,
  );
  while (true) {
    final (nextType, nextSuffix) = _maybeParseSuffixTypeExpression(
      context,
      symbolgraph,
      type,
      suffix,
    );
    if (nextType == null) break;
    type = nextType;
    suffix = nextSuffix;
  }
  return (type, suffix);
}

// Prefix expressions are literals or prefix operators (stuff that can appear
// at the beginning of the list of fragments). If we were parsing a programming
// language, these would be things like `123` or `-x`.
(ReferredType, TokenList) _parsePrefixTypeExpression(
  Context context,
  ParsedSymbolgraph symbolgraph,
  TokenList fragments,
) {
  if (fragments.isEmpty) {
    throw Exception('Unexpected end of type fragments');
  }
  final token = fragments[0];
  final parselet = _prefixParsets[_tokenId(token)];
  if (parselet == null) {
    throw Exception('Invalid type at "${token.path}": $token');
  }
  return parselet(context, symbolgraph, token, fragments.slice(1));
}

// Suffix expressions are infix operators or suffix operators (basically
// anything that isn't a prefix). If we were parsing a programming language,
// these would be things like `x + y`, `z!`, or even `x ? y : z`.
(ReferredType?, TokenList) _maybeParseSuffixTypeExpression(
  Context context,
  ParsedSymbolgraph symbolgraph,
  ReferredType prefixType,
  TokenList fragments,
) {
  if (fragments.isEmpty) return (null, fragments);
  final token = fragments[0];
  final parselet = _suffixParsets[_tokenId(token)];
  if (parselet == null) return (null, fragments);
  return parselet(context, symbolgraph, prefixType, token, fragments.slice(1));
}

// For most tokens, we only care about the kind. But some tokens just have a
// kind of 'text', and the spelling is what distinguishes them.
String _tokenId(Json token) {
  final kind = token['kind'].get<String>();
  if (kind == 'text' || kind == 'keyword') {
    return '$kind: ${token['spelling'].get<String>()}';
  }
  return kind;
}

// ========================
// === Prefix parselets ===
// ========================

typedef PrefixParselet =
    (ReferredType, TokenList) Function(
      Context context,
      ParsedSymbolgraph symbolgraph,
      Json token,
      TokenList fragments,
    );

(ReferredType, TokenList) _typeIdentifierParselet(
  Context context,
  ParsedSymbolgraph symbolgraph,
  Json token,
  TokenList fragments,
) {
  final preciseIdJson = token['preciseIdentifier'];
  if (!preciseIdJson.exists) {
    final spelling = token['spelling'].get<String>();
    if (spelling == 'Self') {
      return (selfType, fragments);
    }
    throw Exception(
      'Type at "${token.path}" has no preciseIdentifier '
      'and is not Self: $token',
    );
  }
  final id = preciseIdJson.get<String>();
  final symbol = symbolgraph.symbols[id];

  if (symbol == null) {
    throw Exception(
      'The type at "${token.path}" does not exist among parsed symbols: $token',
    );
  }

  parseDeclaration(context, symbol, symbolgraph);
  final type = symbol.primaryDeclaration.asDeclaredType;
  return (type, fragments);
}

(ReferredType, TokenList) _tupleParselet(
  Context context,
  ParsedSymbolgraph symbolgraph,
  Json token,
  TokenList fragments,
) {
  var currentFragments = fragments;
  final elements = <TupleElement>[];

  while (currentFragments.isNotEmpty &&
      _tokenId(currentFragments[0]) != 'text: )') {
    String? label;

    if (currentFragments.length > 1 &&
        _tokenId(currentFragments[1]) == 'text: :') {
      label = currentFragments[0]['spelling'].get<String>();
      currentFragments = currentFragments.slice(2);
    }

    final (elementType, nextFragments) = parseType(
      context,
      symbolgraph,
      currentFragments,
    );

    elements.add(TupleElement(label: label, type: elementType));
    currentFragments = nextFragments;

    if (currentFragments.isNotEmpty &&
        _tokenId(currentFragments[0]) == 'text: ,') {
      currentFragments = currentFragments.slice(1);
    }
  }

  if (currentFragments.isNotEmpty &&
      _tokenId(currentFragments[0]) == 'text: )') {
    currentFragments = currentFragments.slice(1);
  } else {
    throw Exception('Expected closing parenthesis for tuple at ${token.path}');
  }

  if (elements.isEmpty) {
    return (voidType, currentFragments);
  }

  if (elements.length == 1) {
    return (elements[0].type, currentFragments);
  }

  return (TupleType(elements), currentFragments);
}

(ReferredType, TokenList) _ignorePrefixParselet(
  Context context,
  ParsedSymbolgraph symbolgraph,
  Json token,
  TokenList fragments,
) {
  if (fragments.isNotEmpty && _tokenId(fragments[0]) == 'text: ') {
    fragments = fragments.slice(1);
  }
  return parseType(context, symbolgraph, fragments);
}

// `any` and `some` qualify an existential or opaque type. The wrapper AST has
// no representation for existential/opaque types or protocol compositions yet,
// so erase the qualifiers and keep the first component type. Protocol
// declarations themselves are tracked separately in
// https://github.com/dart-lang/native/issues/1828.
(ReferredType, TokenList) _typeQualifierParselet(
  Context context,
  ParsedSymbolgraph symbolgraph,
  Json token,
  TokenList fragments,
) => _ignorePrefixParselet(context, symbolgraph, token, fragments);

(ReferredType, TokenList) _inoutParselet(
  Context context,
  ParsedSymbolgraph symbolgraph,
  Json token,
  TokenList fragments,
) {
  final (type, suffix) = _ignorePrefixParselet(
    context,
    symbolgraph,
    token,
    fragments,
  );
  return (InoutType(type), suffix);
}

Map<String, PrefixParselet> _prefixParsets = {
  'typeIdentifier': _typeIdentifierParselet,
  'text: (': _tupleParselet,
  'keyword: inout': _inoutParselet,
  'keyword: borrowing': _ignorePrefixParselet,
  'keyword: consuming': _ignorePrefixParselet,
  'keyword: any': _typeQualifierParselet,
  'keyword: some': _typeQualifierParselet,
};

// ========================
// === Suffix parselets ===
// ========================

typedef SuffixParselet =
    (ReferredType, TokenList) Function(
      Context context,
      ParsedSymbolgraph symbolgraph,
      ReferredType prefixType,
      Json token,
      TokenList fragments,
    );

(ReferredType, TokenList) _optionalParselet(
  Context context,
  ParsedSymbolgraph symbolgraph,
  ReferredType prefixType,
  Json token,
  TokenList fragments,
) => (OptionalType(prefixType), fragments);

(ReferredType, TokenList) _nestedTypeParselet(
  Context context,
  ParsedSymbolgraph symbolgraph,
  ReferredType prefixType,
  Json token,
  TokenList fragments,
) {
  // Parsing Foo.Bar. Foo is in prefixType, and the token is ".". Bar's ID
  // is a globally uniquely identifier. We don't need to use Foo as a namespace.
  // So we can actually completely discard Foo and just parse Bar.
  return parseType(context, symbolgraph, fragments);
}

(ReferredType, TokenList) _genericParamParselet(
  Context context,
  ParsedSymbolgraph symbolgraph,
  ReferredType prefixType,
  Json token,
  TokenList fragments,
) {
  if (prefixType is! DeclaredType) {
    throw Exception(
      'Only DeclaredTypes are parsed before parsing generic parameters, '
      'but got a ${prefixType.runtimeType} at ${token.path}',
    );
  }

  final parsedTypes = <ReferredType>[];
  final malformedException = Exception(
    'Malformed generic parameter list at ${token.path}: '
    'Expected closing >, or a comma , followed by another generic parameter',
  );

  while (fragments.isNotEmpty) {
    final (type, nextFragments) = parseType(context, symbolgraph, fragments);
    parsedTypes.add(type);
    fragments = nextFragments;

    if (fragments.isEmpty) {
      throw malformedException;
    }

    // After parsing a generic parameter, we either expect a comma and another
    // generic parameter, or a '>' to end the list.
    final nextTokenId = _tokenId(fragments[0]);
    if (nextTokenId != 'text: ,' && nextTokenId != 'text: >') {
      throw malformedException;
    }

    fragments = fragments.slice(1);
    if (nextTokenId == 'text: >') {
      break;
    }
  }

  prefixType.typeParams.addAll(parsedTypes);
  return (prefixType, fragments);
}

(ReferredType, TokenList) _parseCompositionOperand(
  Context context,
  ParsedSymbolgraph symbolgraph,
  TokenList fragments,
) {
  var (type, suffix) = _parsePrefixTypeExpression(
    context,
    symbolgraph,
    fragments,
  );

  // Parse suffixes that belong to the operand itself. Leave `?` and `&` for
  // the enclosing type so `Foo & Bar?` is still treated as an optional type
  // and `Foo & Bar & Baz` consumes every component.
  while (suffix.isNotEmpty) {
    final tokenId = _tokenId(suffix[0]);
    if (tokenId == 'text: .') {
      // Parse the nested type without consuming suffixes that belong to the
      // enclosing type.
      (type, suffix) = _parseCompositionOperand(
        context,
        symbolgraph,
        suffix.slice(1),
      );
    } else if (tokenId == 'text: <') {
      (type, suffix) = _genericParamParselet(
        context,
        symbolgraph,
        type,
        suffix[0],
        suffix.slice(1),
      );
    } else {
      break;
    }
  }
  return (type, suffix);
}

// Protocol composition (`any Foo & Bar`) is erased to its first component.
// The wrapper boundary cannot represent a Swift existential composition, and
// the other components are only constraints on the same value.
(ReferredType, TokenList) _protocolCompositionParselet(
  Context context,
  ParsedSymbolgraph symbolgraph,
  ReferredType prefixType,
  Json token,
  TokenList fragments,
) {
  final (_, suffix) = _parseCompositionOperand(context, symbolgraph, fragments);
  return (prefixType, suffix);
}

Map<String, SuffixParselet> _suffixParsets = {
  'text: ?': _optionalParselet,
  'text: .': _nestedTypeParselet,
  'text: <': _genericParamParselet,
  'text: &': _protocolCompositionParselet,
};
