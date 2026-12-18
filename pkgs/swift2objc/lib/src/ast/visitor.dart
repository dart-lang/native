// Copyright (c) 2024, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import '../context.dart';
import 'ast_node.dart';
import 'built_in_declaration.dart';
import 'class_declaration.dart';
import 'compound_declaration.dart';
import 'declaration.dart';
import 'enum_declaration.dart';
import 'extension_declaration.dart';
import 'function_declaration.dart';
import 'globals.dart';
import 'initializer_declaration.dart';
import 'method_declaration.dart';
import 'property_declaration.dart';
import 'protocol_declaration.dart';
import 'referred_type.dart';
import 'struct_declaration.dart';
import 'subscript_declaration.dart';
import 'typealias_declaration.dart';
import 'variable_declaration.dart';

/// Wrapper around [Visitation] to be used by callers.
///
/// The [Visitor] determines the traversal order of the AST, and has helper
/// methods that the [Visitation] calls to visit nodes. The [Visitation] is
/// responsible for what happens at each visited node. The [Visitor] is generic
/// and the [Visitation] contains the specific logic of the traversal.
final class Visitor {
  Visitor(this._context, this._visitation, {bool debug = false})
    : _debug = debug {
    _visitation.visitor = this;
  }

  final Context _context;
  final Visitation _visitation;
  final _seen = <AstNode>{};
  final bool _debug;
  int _indentLevel = 0;

  /// Visits a node.
  void visit(AstNode? node) {
    if (node == null) return;
    if (_debug) _context.logger.info('${'  ' * _indentLevel++}$node');
    if (!_seen.contains(node)) {
      _seen.add(node);
      node.visit(_visitation);
    }
    if (_debug) --_indentLevel;
  }

  /// Helper method for visiting an iterable of nodes.
  void visitAll(Iterable<AstNode> nodes) {
    for (final node in nodes) {
      visit(node);
    }
  }
}

/// Base class for all AST visitations.
///
/// Callers should wrap their [Visitation] in a [Visitor] and invoke its
/// methods, instead of interacting directly with the [Visitation]. This
/// distinction is why [Visitor] and [Visitation] are seperate classes.
///
/// The `visitFoo` methods in this class should reflect the inheritance
/// hierarchy of all AstNodes. Eg `visitChild` should default to calling
/// `visitBase` which should default to calling `visitAstNode`.
///
/// Implementers should implement the specific visit methods for each node type
/// they care about. Any visit methods not implemented will default to calling
/// `node.visitChildren`, which visits the node's children but otherwise doesn't
/// alter the node itself.
abstract class Visitation {
  late final Visitor visitor;

  void visitReferredType(ReferredType node) => visitAstNode(node);
  void visitDeclaredType(DeclaredType node) => visitReferredType(node);
  void visitGenericType(GenericType node) => visitReferredType(node);
  void visitOptionalType(OptionalType node) => visitReferredType(node);
  void visitInoutType(InoutType node) => visitReferredType(node);
  void visitDeclaration(Declaration node) => visitAstNode(node);
  void visitBuiltInDeclaration(BuiltInDeclaration node) =>
      visitDeclaration(node);
  void visitInitializerDeclaration(InitializerDeclaration node) =>
      visitDeclaration(node);
  void visitFunctionDeclaration(FunctionDeclaration node) =>
      visitDeclaration(node);
  void visitSubscriptDeclaration(SubscriptDeclaration node) =>
      visitFunctionDeclaration(node);
  void visitMethodDeclaration(MethodDeclaration node) =>
      visitFunctionDeclaration(node);
  void visitGlobalFunctionDeclaration(GlobalFunctionDeclaration node) =>
      visitFunctionDeclaration(node);
  void visitVariableDeclaration(VariableDeclaration node) =>
      visitDeclaration(node);
  void visitPropertyDeclaration(PropertyDeclaration node) =>
      visitVariableDeclaration(node);
  void visitGlobalVariableDeclaration(GlobalVariableDeclaration node) =>
      visitVariableDeclaration(node);
  void visitCompoundDeclaration(CompoundDeclaration node) =>
      visitDeclaration(node);
  void visitClassDeclaration(ClassDeclaration node) =>
      visitCompoundDeclaration(node);
  void visitProtocolDeclaration(ProtocolDeclaration node) =>
      visitCompoundDeclaration(node);
  void visitStructDeclaration(StructDeclaration node) =>
      visitCompoundDeclaration(node);
  void visitEnumDeclaration(EnumDeclaration node) =>
      visitCompoundDeclaration(node);
  void visitEnumCaseDeclaration(EnumCaseDeclaration node) =>
      visitDeclaration(node);
  void visitTypealiasDeclaration(TypealiasDeclaration node) =>
      visitDeclaration(node);
  void visitTupleType(TupleType node) => visitReferredType(node);
  void visitExtensionDeclaration(ExtensionDeclaration node) =>
      visitDeclaration(node);

  /// Default behavior for all visit methods.
  void visitAstNode(AstNode node) => node.visitChildren(visitor);
}

T visit<T extends Visitation>(
  Context context,
  T visitation,
  Iterable<AstNode> roots, {
  bool debug = false,
}) {
  Visitor(context, visitation, debug: debug).visitAll(roots);
  return visitation;
}
