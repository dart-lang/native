// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import '../config.dart';
import 'ast_node.dart';
import 'availability.dart';
import 'compound_memeber.dart';
import 'function_declaration.dart';
import 'objc_annotatable.dart';
import 'parameter.dart';
import 'referred_type.dart';

/// Describes a subscript declaration for a Swift compound entity
/// (e.g., class, struct).
///
/// A subscript is function-like (params, return type, throws, async), so it
/// implements [FunctionDeclaration] and shares the function transformation
/// path. Unlike a method it can have a setter, so [statements] holds the
/// getter body and [setterStatements] holds the setter body.
class SubscriptDeclaration extends AstNode
    implements FunctionDeclaration, ObjCAnnotatable, CompoundMemeber {
  @override
  String id;

  @override
  String get name => 'subscript';

  @override
  InputConfig? source;

  @override
  final int? lineNumber;

  @override
  List<AvailabilityInfo> availability;

  @override
  bool hasObjCAnnotation;

  @override
  ReferredType returnType;

  @override
  List<Parameter> params;

  @override
  List<GenericType> typeParams;

  @override
  bool throws;

  @override
  bool async;

  @override
  bool isStatic;

  bool mutating;

  bool hasSetter;

  /// The getter body.
  @override
  List<String> statements;

  /// The setter body. Only used if [hasSetter] is true.
  List<String> setterStatements;

  SubscriptDeclaration({
    required this.id,
    required this.source,
    required this.availability,
    required this.returnType,
    required this.params,
    this.lineNumber,
    this.typeParams = const [],
    this.hasObjCAnnotation = false,
    this.throws = false,
    this.async = false,
    this.isStatic = false,
    this.mutating = false,
    this.hasSetter = false,
    this.statements = const [],
    this.setterStatements = const [],
  });

  @override
  void visit(Visitation visitation) =>
      visitation.visitSubscriptDeclaration(this);

  @override
  void visitChildren(Visitor visitor) {
    super.visitChildren(visitor);
    visitor.visitAll(params);
    visitor.visitAll(typeParams);
    visitor.visit(returnType);
  }
}
