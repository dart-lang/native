// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import '../ast/ast.dart' as internal;
import 'public_visitor.dart';

export 'public_visitor.dart';

part 'public_ast_builder.dart';

/// Base class for all Swift public AST nodes.
abstract base class AstNode {
  const AstNode._();

  void accept(Visitor visitor);
}

/// Base class for AST nodes with a name.
abstract base class NamedNode extends AstNode {
  const NamedNode._() : super._();

  /// Original Swift name of this AST node.
  String get originalName;

  /// The name of this AST node.
  ///
  /// Currently read-only and returns [originalName]. Renaming support (a
  /// setter) is planned for a future update.
  String get name => originalName;
}

/// Base class for named declaration AST nodes with a USR.
abstract base class DeclNode extends NamedNode {
  const DeclNode._() : super._();

  /// USR identifier for this declaration.
  String get usr;

  /// Parent node of this declaration, if any.
  ///
  /// Top-level declarations have a `null` parent.
  AstNode? get parent => null;
}

/// Base class for AST nodes that contain Swift members ([Compound] and
/// [Extension]).
abstract base class HasMembers extends AstNode {
  const HasMembers._() : super._();

  /// USR identifier for this declaration.
  String get usr;

  /// Whether this declaration should be included in code generation.
  bool get isIncluded;
  set isIncluded(bool value);

  /// Properties belonging to this declaration.
  List<Property> get properties;

  /// Methods belonging to this declaration.
  List<Method> get methods;

  /// Initializers belonging to this declaration.
  List<Initializer> get initializers;
}

extension on HasMembers {
  void _acceptCommonMembers(Visitor visitor) {
    visitor.visitAll(properties);
    visitor.visitAll(initializers);
    visitor.visitAll(methods);
  }
}

/// Base class for Swift compound type declarations ([ClassDecl], [Struct],
/// [EnumClass]).
abstract base class Compound extends DeclNode implements HasMembers {
  final internal.CompoundDeclaration _compound;

  /// Enclosing [Compound] if this is a nested type, or `null` if top-level.
  @override
  final Compound? parent;

  @override
  late final List<Property> properties = List.unmodifiable(
    _compound.properties.sortedById().map((p) => Property._(this, p)),
  );

  @override
  late final List<Method> methods = List.unmodifiable(
    _compound.methods.sortedById().map((m) => Method._(this, m)),
  );

  @override
  late final List<Initializer> initializers = List.unmodifiable(
    _compound.initializers.sortedById().map((i) => Initializer._(this, i)),
  );

  late final List<DeclNode> _nestedDeclarations;

  /// Nested declarations (compound types and type aliases) inside this
  /// compound declaration.
  List<DeclNode> get nestedDeclarations => _nestedDeclarations;

  Compound._(this._compound, {this.parent}) : super._();

  @override
  String get usr => _compound.id;

  @override
  String get originalName => _compound.name;

  /// Whether this compound declaration should be included in code generation.
  ///
  /// Defaults to `false`. Transitively referenced compounds that are not
  /// explicitly included are generated as stubs.
  @override
  bool get isIncluded => _compound.isIncluded;
  @override
  set isIncluded(bool value) => _compound.isIncluded = value;

  /// Whether extensions on this compound declaration are transitively included
  /// when [isIncluded] is `true`.
  ///
  /// Defaults to `true`.
  bool get includeExtensions => _compound.includeExtensions;
  set includeExtensions(bool value) => _compound.includeExtensions = value;

  void _acceptMembers(Visitor visitor, {Iterable<AstNode> extra = const []}) {
    _acceptCommonMembers(visitor);
    visitor.visitAll(extra);
    visitor.visitAll(nestedDeclarations);
  }
}

/// A Swift class declaration.
final class ClassDecl extends Compound {
  ClassDecl._(internal.ClassDeclaration super._compound, {super.parent})
    : super._();

  @override
  void accept(Visitor visitor) {
    visitor.visitClassDecl(this);
    _acceptMembers(visitor);
  }
}

/// A Swift struct declaration.
final class Struct extends Compound {
  Struct._(internal.StructDeclaration super._compound, {super.parent})
    : super._();

  @override
  void accept(Visitor visitor) {
    visitor.visitStruct(this);
    _acceptMembers(visitor);
  }
}

/// A Swift enum declaration.
final class EnumClass extends Compound {
  /// The cases belonging to this enum.
  late final List<EnumCase> cases = List.unmodifiable(
    (_compound as internal.EnumDeclaration).cases.sortedById().map(
      (c) => EnumCase._(this, c),
    ),
  );

  EnumClass._(internal.EnumDeclaration super._compound, {super.parent})
    : super._();

  @override
  void accept(Visitor visitor) {
    visitor.visitEnum(this);
    _acceptMembers(visitor, extra: cases);
  }
}

/// A Swift extension declaration.
final class Extension extends HasMembers {
  final internal.ExtensionDeclaration _extension;

  /// The [Compound] type that this extension extends.
  final Compound extendedType;

  @override
  late final List<Property> properties = List.unmodifiable(
    _extension.properties.sortedById().map((p) => Property._(this, p)),
  );

  @override
  late final List<Method> methods = List.unmodifiable(
    _extension.methods.sortedById().map((m) => Method._(this, m)),
  );

  @override
  late final List<Initializer> initializers = List.unmodifiable(
    _extension.initializers.sortedById().map((i) => Initializer._(this, i)),
  );

  Extension._(this._extension, {required this.extendedType}) : super._();

  @override
  String get usr => _extension.id;

  /// Whether this extension should be explicitly included in code generation.
  ///
  /// Defaults to `false`. Even when `false`, this extension is included if
  /// [extendedType]`.isIncluded` and [extendedType]`.includeExtensions` are
  /// both `true`.
  @override
  bool get isIncluded => _extension.isIncluded;
  @override
  set isIncluded(bool value) => _extension.isIncluded = value;

  @override
  void accept(Visitor visitor) {
    visitor.visitExtension(this);
    _acceptCommonMembers(visitor);
  }
}

/// A Swift global function declaration.
final class Func extends DeclNode {
  final internal.GlobalFunctionDeclaration _func;

  /// The parameters of this function.
  late final List<Param> params = List.unmodifiable(
    _func.params.map((p) => Param._(this, p)),
  );

  Func._(this._func) : super._();

  @override
  String get usr => _func.id;

  @override
  String get originalName => _func.name;

  bool get throws => _func.throws;
  bool get isAsync => _func.async;

  /// Whether this function should be included in code generation.
  ///
  /// Defaults to `false`.
  bool get isIncluded => _func.isIncluded;
  set isIncluded(bool value) => _func.isIncluded = value;

  @override
  void accept(Visitor visitor) {
    visitor.visitFunc(this);
    visitor.visitAll(params);
  }
}

/// A Swift global variable or constant declaration.
final class Global extends DeclNode {
  final internal.GlobalVariableDeclaration _global;

  Global._(this._global) : super._();

  @override
  String get usr => _global.id;

  @override
  String get originalName => _global.name;

  bool get isConstant => _global.isConstant;
  bool get throws => _global.throws;
  bool get isAsync => _global.async;

  /// Whether this global variable should be included in code generation.
  ///
  /// Defaults to `false`.
  bool get isIncluded => _global.isIncluded;
  set isIncluded(bool value) => _global.isIncluded = value;

  @override
  void accept(Visitor visitor) => visitor.visitGlobal(this);
}

/// A Swift typealias declaration.
final class Typealias extends DeclNode {
  final internal.TypealiasDeclaration _typealias;

  /// Enclosing [Compound] if this is a nested typealias, or `null` if
  /// top-level.
  @override
  final Compound? parent;

  Typealias._(this._typealias, {this.parent}) : super._();

  @override
  String get usr => _typealias.id;

  @override
  String get originalName => _typealias.name;

  /// Whether this typealias declares generic parameters.
  bool get isGeneric => _typealias.typeParams.isNotEmpty;

  @override
  void accept(Visitor visitor) => visitor.visitTypealias(this);
}

/// A Swift method declaration on a [HasMembers] node ([Compound] or
/// [Extension]).
final class Method extends DeclNode {
  final internal.MethodDeclaration _method;

  /// The parent [HasMembers] node containing this method (a [Compound] or
  /// [Extension]).
  @override
  final HasMembers parent;

  /// The parameters of this method.
  late final List<Param> params = List.unmodifiable(
    _method.params.map((p) => Param._(this, p)),
  );

  Method._(this.parent, this._method) : super._();

  @override
  String get usr => _method.id;

  @override
  String get originalName => _method.name;

  bool get isStatic => _method.isStatic;
  bool get isOperator => _method.isOperator;
  bool get throws => _method.throws;
  bool get isAsync => _method.async;

  /// Whether this method should be included in code generation.
  ///
  /// Defaults to `true`.
  bool get isIncluded => _method.isIncluded;
  set isIncluded(bool value) => _method.isIncluded = value;

  @override
  void accept(Visitor visitor) {
    visitor.visitMethod(this);
    visitor.visitAll(params);
  }
}

/// A Swift property declaration on a [HasMembers] node ([Compound] or
/// [Extension]).
final class Property extends DeclNode {
  final internal.PropertyDeclaration _property;

  /// The parent [HasMembers] node containing this property (a [Compound] or
  /// [Extension]).
  @override
  final HasMembers parent;

  Property._(this.parent, this._property) : super._();

  @override
  String get usr => _property.id;

  @override
  String get originalName => _property.name;

  bool get isStatic => _property.isStatic;
  bool get isConstant => _property.isConstant;
  bool get hasSetter => _property.hasSetter;
  bool get throws => _property.throws;
  bool get isAsync => _property.async;

  /// Whether this property should be included in code generation.
  ///
  /// Defaults to `true`.
  bool get isIncluded => _property.isIncluded;
  set isIncluded(bool value) => _property.isIncluded = value;

  @override
  void accept(Visitor visitor) => visitor.visitProperty(this);
}

/// A Swift initializer declaration on a [HasMembers] node ([Compound] or
/// [Extension]).
final class Initializer extends DeclNode {
  final internal.InitializerDeclaration _initializer;

  /// The parent [HasMembers] node containing this initializer (a [Compound] or
  /// [Extension]).
  @override
  final HasMembers parent;

  /// The parameters of this initializer.
  late final List<Param> params = List.unmodifiable(
    _initializer.params.map((p) => Param._(this, p)),
  );

  Initializer._(this.parent, this._initializer) : super._();

  @override
  String get usr => _initializer.id;

  @override
  String get originalName => _initializer.name;

  bool get isFailable => _initializer.isFailable;
  bool get throws => _initializer.throws;
  bool get isAsync => _initializer.async;

  /// Whether this initializer should be included in code generation.
  ///
  /// Defaults to `true`.
  bool get isIncluded => _initializer.isIncluded;
  set isIncluded(bool value) => _initializer.isIncluded = value;

  @override
  void accept(Visitor visitor) {
    visitor.visitInitializer(this);
    visitor.visitAll(params);
  }
}

/// A Swift enum case declaration.
final class EnumCase extends DeclNode {
  final internal.EnumCaseDeclaration _enumCase;

  /// The parent [EnumClass] containing this case.
  @override
  final EnumClass parent;

  /// The associated value parameters of this enum case.
  late final List<Param> params = List.unmodifiable(
    _enumCase.params.map((p) => Param._(this, p)),
  );

  EnumCase._(this.parent, this._enumCase) : super._();

  @override
  String get usr => _enumCase.id;

  @override
  String get originalName => _enumCase.name;

  /// Whether this enum case should be included in code generation.
  ///
  /// Defaults to `true`.
  bool get isIncluded => _enumCase.isIncluded;
  set isIncluded(bool value) => _enumCase.isIncluded = value;

  @override
  void accept(Visitor visitor) {
    visitor.visitEnumCase(this);
    visitor.visitAll(params);
  }
}

/// A parameter of a [Func], [Method], [Initializer], or [EnumCase].
///
/// Parameter renaming is planned for a future update; [name] currently returns
/// [originalName].
final class Param extends NamedNode {
  final internal.Parameter _parameter;

  /// The parent [DeclNode] containing this parameter (a [Func], [Method],
  /// [Initializer], or [EnumCase]).
  final DeclNode parent;

  Param._(this.parent, this._parameter) : super._();

  @override
  String get originalName => _parameter.name;

  @override
  void accept(Visitor visitor) => visitor.visitParam(this);
}
