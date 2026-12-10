// Copyright (c) 2024, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import '../../../../config.dart';
import '../../../_core/interfaces/availability.dart';
import '../../../_core/interfaces/function_declaration.dart';
import '../../../_core/interfaces/is_extension_member.dart';
import '../../../_core/interfaces/objc_annotatable.dart';
import '../../../_core/interfaces/overridable.dart';
import '../../../_core/shared/name_utils.dart';
import '../../../_core/shared/parameter.dart';
import '../../../_core/shared/referred_type.dart';
import '../../../ast_node.dart';

/// Describes a method declaration for a Swift compound entity
/// (e.g, class, structs)
class MethodDeclaration extends AstNode
    implements
        FunctionDeclaration,
        ObjCAnnotatable,
        Overridable,
        IsExtensionMember {
  @override
  String id;

  @override
  String name;

  @override
  InputConfig? source;

  @override
  final int? lineNumber;

  @override
  List<AvailabilityInfo> availability;

  @override
  List<Parameter> params;

  @override
  List<GenericType> typeParams;

  @override
  bool hasObjCAnnotation;

  @override
  bool isOverriding;

  @override
  bool throws;

  @override
  bool async;

  @override
  List<String> statements;

  @override
  ReferredType returnType;

  bool isStatic;

  bool mutating;
  bool isOperator = false;

  @override
  bool isExtensionMember;

  String wrapperName;

  bool isIncluded;

  String get fullName => [name, for (final p in params) p.name].join(':');

  MethodDeclaration({
    required this.id,
    required this.name,
    String? wrapperName,
    required this.source,
    required this.availability,
    required this.returnType,
    required this.params,
    this.lineNumber,
    this.typeParams = const [],
    this.hasObjCAnnotation = false,
    this.statements = const [],
    this.isStatic = false,
    this.isOverriding = false,
    this.throws = false,
    this.async = false,
    this.mutating = false,
    this.isOperator = false,
    this.isExtensionMember = false,
    this.isIncluded = true,
  }) : wrapperName =
           wrapperName ?? (isOperator ? sanitizeIdentifier(name) : name),
       assert(!isStatic || !isOverriding);

  @override
  void visit(Visitation visitation) => visitation.visitMethodDeclaration(this);

  @override
  void visitChildren(Visitor visitor) {
    super.visitChildren(visitor);
    visitor.visitAll(params);
    visitor.visitAll(typeParams);
    visitor.visit(returnType);
  }
}
