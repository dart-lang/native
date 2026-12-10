// Copyright (c) 2024, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import '../../ast/_core/interfaces/compound_declaration.dart';
import '../../ast/_core/interfaces/declaration.dart';
import '../../ast/declarations/compounds/class_declaration.dart';
import '../../ast/declarations/compounds/enum_declaration.dart';
import '../../ast/declarations/compounds/extension_declaration.dart';
import '../../ast/declarations/compounds/protocol_declaration.dart';
import '../../ast/declarations/compounds/struct_declaration.dart';
import '../../ast/declarations/globals/globals.dart';
import '../../ast/visitor.dart';

class FindIncludesVisitation extends Visitation {
  final includes = <Declaration>{};

  @override
  void visitDeclaration(Declaration node) {
    // Only specific top-level / nested declaration types can be included.
  }

  @override
  void visitGlobalFunctionDeclaration(GlobalFunctionDeclaration node) {
    if (!node.isBuiltIn && node.isIncluded) {
      includes.add(node);
    }
  }

  @override
  void visitGlobalVariableDeclaration(GlobalVariableDeclaration node) {
    if (!node.isBuiltIn && node.isIncluded) {
      includes.add(node);
    }
  }

  @override
  void visitExtensionDeclaration(ExtensionDeclaration node) {
    if (node.isBuiltIn) return;
    final target = node.extendedType.declaration;
    final includedByTarget =
        target is CompoundDeclaration &&
        !target.isBuiltIn &&
        target.isIncluded &&
        target.includeExtensions;
    if (node.isIncluded || includedByTarget) {
      includes.add(node);
    }
  }

  @override
  void visitCompoundDeclaration(CompoundDeclaration node) {
    if (!node.isBuiltIn && node.isIncluded) {
      includes.add(node);
    }

    // Visit nested declarations even if this declaration is excluded, so
    // nested declarations may be included independently (stubbing the parent).
    node.nestedDeclarations.forEach(visitor.visit);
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
    // Already did all the children visiting in the other visitors.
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

  void _visitIncludedCompoundMembers(CompoundDeclaration node) {
    visitor.visitAll(node.properties.where((p) => p.isIncluded));
    visitor.visitAll(node.methods.where((m) => m.isIncluded));
    visitor.visitAll(node.initializers.where((i) => i.isIncluded));
    visitor.visitAll(node.typeParams);
    visitor.visitAll(node.nestedDeclarations);
  }

  @override
  void visitDeclaration(Declaration node) {
    directTransitives.add(node);
    node.visitChildren(visitor);
  }

  @override
  void visitClassDeclaration(ClassDeclaration node) {
    directTransitives.add(node);
    if (includes.contains(node)) {
      _visitIncludedCompoundMembers(node);
      visitor.visit(node.wrappedInstance);
      visitor.visit(node.wrapperInitializer);
    }

    // Always visit the super type, protocols, and nesting parent, regardless of
    // whether the node is directly included. This ensures that super types etc
    // of stubs are also stubs, rather than being omitted like the rest of the
    // stub's children.
    visitor.visit(node.superClass);
    visitor.visitAll(node.conformedProtocols);
    visitor.visit(node.nestingParent);
  }

  @override
  void visitProtocolDeclaration(ProtocolDeclaration node) {
    directTransitives.add(node);
    if (includes.contains(node)) {
      _visitIncludedCompoundMembers(node);
    }

    // See visitClassDeclaration.
    visitor.visitAll(node.conformedProtocols);
    visitor.visit(node.nestingParent);
  }

  @override
  void visitStructDeclaration(StructDeclaration node) {
    directTransitives.add(node);
    if (includes.contains(node)) {
      _visitIncludedCompoundMembers(node);
    }

    // See visitClassDeclaration.
    visitor.visitAll(node.conformedProtocols);
    visitor.visit(node.nestingParent);
  }

  @override
  void visitEnumDeclaration(EnumDeclaration node) {
    directTransitives.add(node);
    if (includes.contains(node)) {
      visitor.visitAll(node.cases.where((c) => c.isIncluded));
      _visitIncludedCompoundMembers(node);
    }

    // See visitClassDeclaration.
    visitor.visitAll(node.conformedProtocols);
    visitor.visit(node.nestingParent);
  }

  @override
  void visitExtensionDeclaration(ExtensionDeclaration node) {
    directTransitives.add(node);
    if (includes.contains(node)) {
      visitor.visit(node.extendedType);
      visitor.visitAll(node.properties.where((p) => p.isIncluded));
      visitor.visitAll(node.methods.where((m) => m.isIncluded));
      visitor.visitAll(node.initializers.where((i) => i.isIncluded));
    }
  }
}
