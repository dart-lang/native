// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import '../ast/ast.dart';
import '../collection_utils.dart';

/// Deduplicates overloaded methods and initializers with the same `fullName`
/// on compound declarations.
///
/// Must run after `PruneUnavailableVisitation`, `ApplyFiltersVisitation`, and
/// `PruneUninhabitedVisitation` so neither an unavailable, excluded
/// (`isIncluded == false`), nor uninhabited overload shadows an available
/// included one, and before dependency discovery so dropped overloads do not
/// pull in transitive dependencies.
class DedupeMembersVisitation extends Visitation {
  @override
  void visitDeclaration(Declaration node) {}

  @override
  void visitCompoundDeclaration(CompoundDeclaration node) {
    node.methods = node.methods.dedupeBy((m) => m.fullName).toList();
    node.initializers = node.initializers.dedupeBy((i) => i.fullName).toList();
    visitor.visitAll(node.nestedDeclarations);
  }
}
