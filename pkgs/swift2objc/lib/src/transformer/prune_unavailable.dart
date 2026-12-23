// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import '../ast/ast.dart';

/// Removes unconditionally unavailable (`@available(*, unavailable)`) members
/// and nested declarations from compound and extension declarations.
class PruneUnavailableVisitation extends Visitation {
  static List<T> _availableOnly<T extends Availability>(List<T> items) =>
      items.where((item) => !item.isUnconditionallyUnavailable).toList();

  @override
  void visitDeclaration(Declaration node) {}

  @override
  void visitCompoundDeclaration(CompoundDeclaration node) {
    node.methods = _availableOnly(node.methods);
    node.properties = _availableOnly(node.properties);
    node.initializers = _availableOnly(node.initializers);
    node.nestedDeclarations = _availableOnly(node.nestedDeclarations);
    visitor.visitAll(node.nestedDeclarations);
  }

  @override
  void visitEnumDeclaration(EnumDeclaration node) {
    node.cases = _availableOnly(node.cases);
    visitCompoundDeclaration(node);
  }

  @override
  void visitExtensionDeclaration(ExtensionDeclaration node) {
    node.methods = _availableOnly(node.methods);
    node.properties = _availableOnly(node.properties);
    node.initializers = _availableOnly(node.initializers);
  }
}
