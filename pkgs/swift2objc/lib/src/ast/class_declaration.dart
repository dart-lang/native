// Copyright (c) 2024, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import '../config.dart';
import 'ast_node.dart';
import 'availability.dart';
import 'built_in_declaration.dart';
import 'compound_declaration.dart';
import 'declaration.dart';
import 'initializer_declaration.dart';
import 'method_declaration.dart';
import 'nestable_declaration.dart';
import 'objc_annotatable.dart';
import 'property_declaration.dart';
import 'protocol_declaration.dart';
import 'referred_type.dart';

/// Describes the declaration of a Swift class.
class ClassDeclaration extends AstNode
    implements CompoundDeclaration, ObjCAnnotatable {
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
  List<DeclaredType<ProtocolDeclaration>> conformedProtocols;

  @override
  List<GenericType> typeParams;

  @override
  bool hasObjCAnnotation;

  /// Super class can only be a class declaration or
  /// NSObject built-in declaration
  DeclaredType<Declaration>? superClass;

  /// If this class is a wrapper for another entity (class, struct, etc)
  bool isWrapper;

  // Whether this is a stub wrapper.
  bool isStub;

  /// The original entity type that this class wraps, even when uninhabited
  /// (e.g. a caseless enum with no [wrappedInstance]).
  ReferredType? wrappedType;

  /// An instance of the original entity that this class is wraping
  PropertyDeclaration? wrappedInstance;

  /// An initializer that accepts an instance of the original being wrapped
  InitializerDeclaration? wrapperInitializer;

  /// The name of a private typealias emitted in this wrapper class that aliases
  /// the wrapped type for use in expression position, if needed.
  String? wrappedTypeAliasName;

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

  ClassDeclaration({
    required this.id,
    required this.name,
    required this.source,
    required this.availability,
    this.lineNumber,
    this.properties = const [],
    this.methods = const [],
    this.nestingParent,
    this.nestedDeclarations = const [],
    this.conformedProtocols = const [],
    this.typeParams = const [],
    this.hasObjCAnnotation = false,
    this.superClass,
    this.isWrapper = false,
    this.isStub = false,
    this.wrappedType,
    this.wrappedInstance,
    this.wrapperInitializer,
    this.wrappedTypeAliasName,
    this.initializers = const [],
    this.isIncluded = false,
    this.includeExtensions = true,
  }) : assert(
         superClass == null ||
             superClass.declaration is ClassDeclaration ||
             superClass.sameAs(objectType),
       );

  @override
  void visit(Visitation visitation) => visitation.visitClassDeclaration(this);

  @override
  void visitChildren(Visitor visitor) {
    super.visitChildren(visitor);
    visitor.visitAll(properties);
    visitor.visitAll(methods);
    visitor.visitAll(conformedProtocols);
    visitor.visitAll(typeParams);
    visitor.visit(superClass);
    visitor.visit(wrappedType);
    visitor.visit(wrappedInstance);
    visitor.visit(wrapperInitializer);
    visitor.visitAll(initializers);
    visitor.visit(nestingParent);
    visitor.visitAll(nestedDeclarations);
  }
}
