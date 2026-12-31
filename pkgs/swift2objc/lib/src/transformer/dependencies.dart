// Copyright (c) 2024, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import '../ast/ast.dart';

bool _isUnavailable(Declaration node) {
  if (node.isUnconditionallyUnavailable) return true;
  if (node case InnerNestableDeclaration(:final nestingParent?)) {
    return _isUnavailable(nestingParent);
  }
  return false;
}

class FindIncludesVisitation extends Visitation {
  final includes = <Declaration>{};

  @override
  void visitDeclaration(Declaration node) {}

  @override
  void visitGlobalFunctionDeclaration(GlobalFunctionDeclaration node) {
    if (!node.isBuiltIn && !_isUnavailable(node) && node.isIncluded) {
      includes.add(node);
    }
  }

  @override
  void visitGlobalVariableDeclaration(GlobalVariableDeclaration node) {
    if (!node.isBuiltIn && !_isUnavailable(node) && node.isIncluded) {
      includes.add(node);
    }
  }

  @override
  void visitExtensionDeclaration(ExtensionDeclaration node) {
    if (node.isBuiltIn || _isUnavailable(node)) return;
    final target = node.extendedType.declaration;
    if (target is! CompoundDeclaration ||
        target.isBuiltIn ||
        _isUnavailable(target)) {
      return;
    }
    if (node.properties.isEmpty &&
        node.methods.isEmpty &&
        node.initializers.isEmpty) {
      return;
    }

    final includedByTarget = target.isIncluded && target.includeExtensions;
    if (node.isIncluded || includedByTarget) {
      includes.add(node);
    }
  }

  @override
  void visitCompoundDeclaration(CompoundDeclaration node) {
    if (_isUnavailable(node)) return;
    if (!node.isBuiltIn && node.isIncluded) {
      includes.add(node);
    }

    // Visit the nested declarations even if this declaration is filtered. That
    // way the nested declarations may be included (in which case this
    // declaration would be stubbed).
    visitor.visitAll(node.nestedDeclarations);
  }
}

class ListDeclsVisitation extends Visitation {
  final Set<Declaration> includes;
  final Set<Declaration> directTransitives;
  final topLevelDecls = <Declaration>{};
  final extensionDecls = <ExtensionDeclaration>{};
  final stubDecls = <Declaration>{};

  ListDeclsVisitation(this.includes, this.directTransitives);

  @override
  void visitDeclaration(Declaration node) {
    // Already did all the children visitiing in the other visitors.
  }

  @override
  void visitGlobalFunctionDeclaration(GlobalFunctionDeclaration node) {
    topLevelDecls.add(node);
  }

  @override
  void visitGlobalVariableDeclaration(GlobalVariableDeclaration node) {
    topLevelDecls.add(node);
  }

  @override
  void visitExtensionDeclaration(ExtensionDeclaration node) {
    extensionDecls.add(node);
  }

  @override
  void visitCompoundDeclaration(CompoundDeclaration node) {
    // Don't add nested classes etc to the top level declarations.
    if (node.nestingParent == null) topLevelDecls.add(node);

    if (!includes.contains(node) && directTransitives.contains(node)) {
      stubDecls.add(node);
    }
  }
}

class FindDirectTransitiveDepsVisitation extends Visitation {
  final Set<Declaration> includes;
  final directTransitives = <Declaration>{};

  FindDirectTransitiveDepsVisitation(this.includes);

  void _visitImpl(Declaration node, bool forceVisitChildren) {
    directTransitives.add(node);
    if (forceVisitChildren || includes.contains(node)) {
      node.visitChildren(visitor);
    }
  }

  @override
  void visitDeclaration(Declaration node) => _visitImpl(node, true);

  @override
  void visitCompoundDeclaration(CompoundDeclaration node) {
    _visitImpl(node, false);

    // Always visit the protocols and nesting parent, regardless of whether the
    // node is directly included. This ensures that protocols etc of stubs are
    // also stubs, rather than being omitted like the rest of the stub's
    // children.
    visitor.visitAll(node.conformedProtocols);
    visitor.visit(node.nestingParent);
  }

  @override
  void visitClassDeclaration(ClassDeclaration node) {
    visitCompoundDeclaration(node);

    // Always visit the super type as well, so super types of stubbed classes
    // are also stubs.
    visitor.visit(node.superClass);
  }
}
