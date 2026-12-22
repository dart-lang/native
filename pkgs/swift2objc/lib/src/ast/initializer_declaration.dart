// Copyright (c) 2024, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import '../config.dart';
import 'ast_node.dart';
import 'availability.dart';
import 'can_async.dart';
import 'can_throw.dart';
import 'declaration.dart';
import 'executable.dart';
import 'is_extension_member.dart';
import 'objc_annotatable.dart';
import 'overridable.dart';
import 'parameter.dart';
import 'parameterizable.dart';

/// Describes an initializer for a Swift compound entity (e.g, class, structs)
class InitializerDeclaration extends AstNode
    implements
        Declaration,
        Executable,
        Parameterizable,
        ObjCAnnotatable,
        Overridable,
        CanThrow,
        CanAsync,
        IsExtensionMember {
  @override
  String id;

  @override
  String get name => 'init';

  @override
  InputConfig? source;

  @override
  final int? lineNumber;

  @override
  List<AvailabilityInfo> availability;

  @override
  bool hasObjCAnnotation;

  @override
  bool isOverriding;

  @override
  bool throws;

  @override
  bool async;

  bool isFailable;

  @override
  bool isExtensionMember;

  @override
  List<Parameter> params;

  @override
  List<String> statements;

  bool isIncluded;

  String get fullName => [name, for (final p in params) p.name].join(':');

  InitializerDeclaration({
    required this.id,
    required this.source,
    this.lineNumber,
    required this.availability,
    required this.params,
    this.statements = const [],
    required this.hasObjCAnnotation,
    required this.isOverriding,
    required this.throws,
    required this.async,
    required this.isFailable,
    this.isExtensionMember = false,
    this.isIncluded = true,
  });

  @override
  void visit(Visitation visitation) =>
      visitation.visitInitializerDeclaration(this);

  @override
  void visitChildren(Visitor visitor) {
    super.visitChildren(visitor);
    visitor.visitAll(params);
  }
}
