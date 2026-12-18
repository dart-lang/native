// Copyright (c) 2024, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import '../config.dart';
import 'ast_node.dart';
import 'availability.dart';
import 'compound_declaration.dart';
import 'initializer_declaration.dart';
import 'method_declaration.dart';
import 'nestable_declaration.dart';
import 'property_declaration.dart';
import 'protocol_declaration.dart';
import 'referred_type.dart';
import 'subscript_declaration.dart';

/// Describes the declaration of a Swift struct.
class StructDeclaration extends AstNode implements CompoundDeclaration {
  @override
  String id;

  @override
  String name;

  @override
  InputConfig? source;

  @override
  List<AvailabilityInfo> availability;

  @override
  final int? lineNumber;

  @override
  List<PropertyDeclaration> properties;

  @override
  List<MethodDeclaration> methods;

  @override
  List<SubscriptDeclaration> subscripts;

  @override
  List<DeclaredType<ProtocolDeclaration>> conformedProtocols;

  @override
  List<GenericType> typeParams;

  @override
  List<InitializerDeclaration> initializers;

  @override
  OuterNestableDeclaration? nestingParent;

  @override
  List<InnerNestableDeclaration> nestedDeclarations;

  @override
  bool isIncluded;

  @override
  bool includeExtensions;

  StructDeclaration({
    required this.id,
    required this.name,
    required this.source,
    this.lineNumber,
    required this.availability,
    this.properties = const [],
    this.methods = const [],
    this.subscripts = const [],
    this.initializers = const [],
    this.conformedProtocols = const [],
    this.typeParams = const [],
    this.nestingParent,
    this.nestedDeclarations = const [],
    this.isIncluded = false,
    this.includeExtensions = true,
  });

  @override
  void visit(Visitation visitation) => visitation.visitStructDeclaration(this);

  @override
  void visitChildren(Visitor visitor) {
    super.visitChildren(visitor);
    visitor.visitAll(properties);
    visitor.visitAll(methods);
    visitor.visitAll(subscripts);
    visitor.visitAll(conformedProtocols);
    visitor.visitAll(typeParams);
    visitor.visitAll(initializers);
    visitor.visit(nestingParent);
    visitor.visitAll(nestedDeclarations);
  }
}
