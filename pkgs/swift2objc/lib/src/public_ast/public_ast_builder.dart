// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import '../ast/_core/interfaces/compound_declaration.dart' as internal;
import '../ast/_core/interfaces/declaration.dart' as internal;
import '../ast/declarations/compounds/class_declaration.dart' as internal;
import '../ast/declarations/compounds/enum_declaration.dart' as internal;
import '../ast/declarations/compounds/extension_declaration.dart' as internal;
import '../ast/declarations/compounds/struct_declaration.dart' as internal;
import '../ast/declarations/globals/globals.dart' as internal;
import 'public_ast.dart';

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

    final nested = <Compound>[];
    final node = switch (decl) {
      final internal.ClassDeclaration c => SwiftClass(
        c,
        parent: parent,
        nestedDeclarations: nested,
      ),
      final internal.StructDeclaration s => Struct(
        s,
        parent: parent,
        nestedDeclarations: nested,
      ),
      final internal.EnumDeclaration e => EnumClass(
        e,
        parent: parent,
        nestedDeclarations: nested,
      ),
      _ => null,
    };
    if (node == null) return null;

    compounds[decl] = node;

    for (final child in decl.nestedDeclarations) {
      if (child is internal.CompoundDeclaration) {
        final childNode = buildCompound(child, parent: node);
        if (childNode != null) {
          nested.add(childNode);
        }
      }
    }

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

  final roots = <AstNode>[];
  for (final decl in nonBuiltIn) {
    final node = switch (decl) {
      final internal.CompoundDeclaration c when c.nestingParent == null =>
        compounds[c],
      final internal.GlobalFunctionDeclaration f => Func(f),
      final internal.GlobalVariableDeclaration g => Global(g),
      final internal.ExtensionDeclaration e => _buildExtension(
        e,
        buildCompound,
      ),
      _ => null,
    };
    if (node != null) {
      roots.add(node);
    }
  }

  return roots;
}

Extension? _buildExtension(
  internal.ExtensionDeclaration decl,
  Compound? Function(internal.CompoundDeclaration) buildCompound,
) {
  final target = decl.extendedType.declaration;
  if (target is! internal.CompoundDeclaration || target.isBuiltIn) return null;

  final extendedType = buildCompound(target);
  if (extendedType == null) return null;

  return Extension(decl, extendedType: extendedType);
}
