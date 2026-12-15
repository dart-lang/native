// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import '../ast/ast.dart';

/// Prunes excluded members from compound and extension declarations in-place.
class ApplyFiltersVisitation extends Visitation {
  @override
  void visitDeclaration(Declaration node) {}

  @override
  void visitCompoundDeclaration(CompoundDeclaration node) {
    node.properties = node.properties.where((p) => p.isIncluded).toList();
    node.methods = node.methods.where((m) => m.isIncluded).toList();
    node.initializers = node.initializers.where((i) => i.isIncluded).toList();
    visitor.visitAll(node.nestedDeclarations);
  }

  @override
  void visitEnumDeclaration(EnumDeclaration node) {
    node.cases = node.cases.where((c) => c.isIncluded).toList();
    visitCompoundDeclaration(node);
  }

  @override
  void visitExtensionDeclaration(ExtensionDeclaration node) {
    node.properties = node.properties.where((p) => p.isIncluded).toList();
    node.methods = node.methods.where((m) => m.isIncluded).toList();
    node.initializers = node.initializers.where((i) => i.isIncluded).toList();
  }
}

/// Temporary bridge that applies the legacy `include` callback to per-node
/// `isIncluded` flags on top-level and nested declarations.
class ApplyIncludeCallbackVisitation extends Visitation {
  final bool Function(Declaration) filter;

  ApplyIncludeCallbackVisitation(this.filter);

  @override
  void visitDeclaration(Declaration node) {}

  @override
  void visitGlobalFunctionDeclaration(GlobalFunctionDeclaration node) {
    if (!node.isBuiltIn) {
      node.isIncluded = filter(node);
    }
  }

  @override
  void visitGlobalVariableDeclaration(GlobalVariableDeclaration node) {
    if (!node.isBuiltIn) {
      node.isIncluded = filter(node);
    }
  }

  @override
  void visitCompoundDeclaration(CompoundDeclaration node) {
    if (!node.isBuiltIn) {
      node.isIncluded = filter(node);
    }
    visitor.visitAll(node.nestedDeclarations);
  }
}
