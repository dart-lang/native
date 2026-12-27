// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import '../ast/ast.dart';

/// Returns true if [type] is or contains an uninhabited type (such as a
/// caseless enum), which has no `wrappedInstance` and cannot be wrapped or
/// unwrapped.
bool containsUninhabitedType(ReferredType type) => switch (type) {
  DeclaredType(:final declaration, :final typeParams) =>
    switch (declaration) {
          EnumDeclaration(:final hasCases) => !hasCases,
          TypealiasDeclaration(:final target) => containsUninhabitedType(
            target,
          ),
          _ => false,
        } ||
        typeParams.any(containsUninhabitedType),
  OptionalType(:final child) ||
  InoutType(:final child) => containsUninhabitedType(child),
  TupleType(:final elements) => elements.any(
    (e) => containsUninhabitedType(e.type),
  ),
  GenericType() => false,
};

bool _hasUninhabitedParams(List<Parameter> params) =>
    params.any((p) => containsUninhabitedType(p.type));

bool _hasUninhabitedSignature(FunctionDeclaration fn) =>
    containsUninhabitedType(fn.returnType) || _hasUninhabitedParams(fn.params);

/// Prunes uninhabited members and declarations in-place:
/// - Instance members, operators, and initializers on caseless enums and their
///   extensions.
/// - Properties, methods, initializers, and enum cases whose signatures
///   reference an uninhabited type.
/// - Top-level global functions and variables whose signatures reference an
///   uninhabited type (by marking `isIncluded = false`).
class PruneUninhabitedVisitation extends Visitation {
  static bool _isCaselessEnum(Declaration? d) =>
      d is EnumDeclaration && !d.hasCases;

  static bool _keepProperty(PropertyDeclaration p, {required bool caseless}) =>
      (!caseless || p.isStatic) && !containsUninhabitedType(p.type);

  static bool _keepMethod(MethodDeclaration m, {required bool caseless}) =>
      (!caseless || (m.isStatic && !m.isOperator)) &&
      !_hasUninhabitedSignature(m);

  static bool _keepInitializer(
    InitializerDeclaration i, {
    required bool caseless,
  }) => !caseless && !_hasUninhabitedParams(i.params);

  @override
  void visitDeclaration(Declaration node) {}

  @override
  void visitCompoundDeclaration(CompoundDeclaration node) {
    final caseless = _isCaselessEnum(node);
    node.properties = node.properties
        .where((p) => _keepProperty(p, caseless: caseless))
        .toList();
    node.methods = node.methods
        .where((m) => _keepMethod(m, caseless: caseless))
        .toList();
    node.initializers = node.initializers
        .where((i) => _keepInitializer(i, caseless: caseless))
        .toList();
    visitor.visitAll(node.nestedDeclarations);
  }

  @override
  void visitEnumDeclaration(EnumDeclaration node) {
    if (!node.hasCases) {
      assert(node.cases.isEmpty);
    } else {
      node.cases = node.cases
          .where((c) => !_hasUninhabitedParams(c.params))
          .toList();
    }
    visitCompoundDeclaration(node);
  }

  @override
  void visitExtensionDeclaration(ExtensionDeclaration node) {
    final target = switch (node.extendedType.aliasedType) {
      DeclaredType(:final declaration) => declaration,
      _ => null,
    };
    final caseless = _isCaselessEnum(target);
    node.properties = node.properties
        .where((p) => _keepProperty(p, caseless: caseless))
        .toList();
    node.methods = node.methods
        .where((m) => _keepMethod(m, caseless: caseless))
        .toList();
    node.initializers = node.initializers
        .where((i) => _keepInitializer(i, caseless: caseless))
        .toList();
  }

  @override
  void visitGlobalFunctionDeclaration(GlobalFunctionDeclaration node) {
    if (_hasUninhabitedSignature(node)) {
      node.isIncluded = false;
    }
  }

  @override
  void visitGlobalVariableDeclaration(GlobalVariableDeclaration node) {
    if (containsUninhabitedType(node.type)) {
      node.isIncluded = false;
    }
  }
}
