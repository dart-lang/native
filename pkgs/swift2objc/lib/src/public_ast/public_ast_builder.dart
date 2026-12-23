// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

part of 'public_ast.dart';

/// Builds public [AstNode] wrappers from parsed internal declarations.
///
/// Built-in declarations are excluded. [Compound] wrappers are cached so that
/// [Extension.extendedType] and nested [Compound.parent] references share the
/// exact same wrapper instance.
List<AstNode> buildPublicAst(Iterable<internal.Declaration> declarations) {
  final compounds = <internal.CompoundDeclaration, Compound>{};

  Compound? buildCompound(
    internal.CompoundDeclaration decl, {
    Compound? parent,
  }) {
    final existing = compounds[decl];
    if (existing != null) return existing;

    final node = switch (decl) {
      final internal.ClassDeclaration c => ClassDecl._(c, parent: parent),
      final internal.StructDeclaration s => Struct._(s, parent: parent),
      final internal.EnumDeclaration e => EnumClass._(e, parent: parent),
      _ => null,
    };
    if (node == null) return null;

    compounds[decl] = node;

    node._nestedDeclarations = List.unmodifiable([
      for (final child in decl.nestedDeclarations.sortedById())
        ?switch (child) {
          final internal.CompoundDeclaration c => buildCompound(
            c,
            parent: node,
          ),
          final internal.TypealiasDeclaration t => Typealias._(t, parent: node),
          _ => null,
        },
    ]);

    return node;
  }

  final nonBuiltIn = declarations.where((d) => !d.isBuiltIn).sortedById();

  // First pass: register top-level compounds (and recursively their nested
  // compounds) so extensions resolve to the same Compound instance and nested
  // compounds preserve their parent regardless of ordering.
  for (final decl in nonBuiltIn) {
    if (decl is internal.CompoundDeclaration && decl.nestingParent == null) {
      buildCompound(decl);
    }
  }

  return [
    for (final decl in nonBuiltIn)
      ?switch (decl) {
        final internal.CompoundDeclaration c when c.nestingParent == null =>
          compounds[c],
        final internal.GlobalFunctionDeclaration f => Func._(f),
        final internal.GlobalVariableDeclaration g => Global._(g),
        final internal.TypealiasDeclaration t => Typealias._(t),
        final internal.ExtensionDeclaration e => _buildExtension(e, compounds),
        _ => null,
      },
  ];
}

Extension? _buildExtension(
  internal.ExtensionDeclaration decl,
  Map<internal.CompoundDeclaration, Compound> compounds,
) {
  final target = decl.extendedType.declaration;
  if (target is! internal.CompoundDeclaration) return null;

  final extendedType = compounds[target];
  if (extendedType == null) return null;

  return Extension._(decl, extendedType: extendedType);
}
