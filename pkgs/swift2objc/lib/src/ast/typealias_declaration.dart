// Copyright (c) 2025, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import '../config.dart';
import 'ast_node.dart';
import 'availability.dart';
import 'nestable_declaration.dart';
import 'referred_type.dart';
import 'type_parameterizable.dart';

/// Describes the declaration of a Swift class.
class TypealiasDeclaration extends AstNode
    implements InnerNestableDeclaration, TypeParameterizable {
  @override
  final String id;

  @override
  final String name;

  @override
  InputConfig? source;

  @override
  final int? lineNumber;

  @override
  List<AvailabilityInfo> availability;

  /// The type this alias resolves to.
  ///
  /// For generic aliases, generic parameter references are represented as
  /// [GenericType]s.
  final ReferredType target;

  /// Generic parameters declared by this typealias, if any.
  ///
  /// Generic parameter constraints (`where` clauses and inline constraints)
  /// are not represented in the AST yet.
  @override
  final List<GenericType> typeParams;

  @override
  OuterNestableDeclaration? nestingParent;

  TypealiasDeclaration({
    required this.id,
    required this.name,
    required this.source,
    this.lineNumber,
    required this.target,
    required this.availability,
    this.typeParams = const [],
  });

  @override
  void visit(Visitation visitation) =>
      visitation.visitTypealiasDeclaration(this);

  @override
  void visitChildren(Visitor visitor) {
    super.visitChildren(visitor);
    visitor.visit(target);
    visitor.visitAll(typeParams);
  }
}
