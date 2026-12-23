// Copyright (c) 2024, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import '../config.dart';
import 'ast_node.dart';
import 'availability.dart';
import 'compound_declaration.dart';
import 'declaration.dart';
import 'initializer_declaration.dart';
import 'method_declaration.dart';
import 'nestable_declaration.dart';
import 'parameter.dart';
import 'parameterizable.dart';
import 'property_declaration.dart';
import 'protocol_declaration.dart';
import 'referred_type.dart';

/// Describes the declaration of a Swift enum.
class EnumDeclaration extends AstNode implements CompoundDeclaration {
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

  List<EnumCaseDeclaration> cases;

  /// Whether the source enum declares any cases (including unparsed or
  /// filtered ones). Caseless enums are uninhabited and cannot be
  /// instantiated.
  final bool hasCases;

  @override
  List<PropertyDeclaration> properties;

  @override
  List<MethodDeclaration> methods;

  @override
  List<InitializerDeclaration> initializers;

  @override
  List<GenericType> typeParams;

  @override
  List<DeclaredType<ProtocolDeclaration>> conformedProtocols;

  @override
  OuterNestableDeclaration? nestingParent;

  @override
  List<InnerNestableDeclaration> nestedDeclarations;

  @override
  bool isIncluded;

  @override
  bool includeExtensions;

  EnumDeclaration({
    required this.id,
    required this.name,
    required this.source,
    required this.availability,
    this.lineNumber,
    required this.cases,
    required this.hasCases,
    required this.properties,
    required this.methods,
    required this.initializers,
    this.conformedProtocols = const [],
    this.typeParams = const [],
    this.nestingParent,
    this.nestedDeclarations = const [],
    this.isIncluded = false,
    this.includeExtensions = true,
  }) : assert(hasCases || cases.isEmpty);

  @override
  void visit(Visitation visitation) => visitation.visitEnumDeclaration(this);

  @override
  void visitChildren(Visitor visitor) {
    super.visitChildren(visitor);
    visitor.visitAll(cases);
    visitor.visitAll(properties);
    visitor.visitAll(methods);
    visitor.visitAll(initializers);
    visitor.visitAll(typeParams);
    visitor.visitAll(conformedProtocols);
    visitor.visit(nestingParent);
    visitor.visitAll(nestedDeclarations);
  }
}

/// Describes the declaration of a Swift enum case.
class EnumCaseDeclaration extends AstNode
    implements Declaration, Parameterizable {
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
  List<EnumCaseParam> params;

  bool isIncluded;

  EnumCaseDeclaration({
    required this.id,
    required this.name,
    required this.source,
    this.lineNumber,
    required this.availability,
    required this.params,
    this.isIncluded = true,
  });

  @override
  void visit(Visitation visitation) =>
      visitation.visitEnumCaseDeclaration(this);

  @override
  void visitChildren(Visitor visitor) {
    super.visitChildren(visitor);
    visitor.visitAll(params);
  }

  @override
  String toString() => '$name(${params.map((p) => '$p').join(', ')})';
}

/// Describes an associated value of a Swift enum case.
class EnumCaseParam extends AstNode implements Parameter {
  @override
  String name;

  @override
  ReferredType type;

  @override
  covariant Null internalName;

  EnumCaseParam({required this.name, required this.type});

  @override
  void visitChildren(Visitor visitor) {
    super.visitChildren(visitor);
    visitor.visit(type);
  }

  @override
  String toString() => '${name == '' ? '' : '$name: '}$type';
}
