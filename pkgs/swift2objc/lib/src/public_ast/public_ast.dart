// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import '../ast/_core/interfaces/compound_declaration.dart' as internal;
import '../ast/_core/shared/parameter.dart' as internal;
import '../ast/declarations/compounds/class_declaration.dart' as internal;
import '../ast/declarations/compounds/enum_declaration.dart' as internal;
import '../ast/declarations/compounds/extension_declaration.dart' as internal;
import '../ast/declarations/compounds/members/initializer_declaration.dart'
    as internal;
import '../ast/declarations/compounds/members/method_declaration.dart'
    as internal;
import '../ast/declarations/compounds/members/property_declaration.dart'
    as internal;
import '../ast/declarations/compounds/struct_declaration.dart' as internal;
import '../ast/declarations/globals/globals.dart' as internal;
import 'public_visitor.dart';

export 'public_visitor.dart';

/// Base class for all Swift public AST nodes.
abstract class AstNode {
  const AstNode();

  void accept(Visitor visitor);
}

/// Base class for AST nodes with a name.
abstract class NamedNode extends AstNode {
  const NamedNode();

  /// Original Swift name of this AST node.
  String get originalName;

  /// The generated wrapper name for this AST node.
  String get name;
  set name(String value);
}

/// Base class for named declaration AST nodes with a USR.
abstract class DeclNode extends NamedNode {
  const DeclNode();

  /// USR identifier for this declaration.
  String get usr;
}

/// Base class for Swift compound type declarations ([SwiftClass], [Struct],
/// [EnumClass]).
abstract class Compound extends DeclNode {
  final internal.CompoundDeclaration _compound;

  /// Enclosing [Compound] if this is a nested type, or `null` if top-level.
  final Compound? parent;

  /// Properties belonging to this compound declaration.
  late final List<Property> properties = _compound.properties
      .map((p) => Property(this, p))
      .toList();

  /// Methods belonging to this compound declaration.
  late final List<Method> methods = _compound.methods
      .map((m) => Method(this, m))
      .toList();

  /// Initializers belonging to this compound declaration.
  late final List<Initializer> initializers = _compound.initializers
      .map((i) => Initializer(this, i))
      .toList();

  /// Nested type declarations inside this compound declaration.
  final List<Compound> nestedDeclarations;

  Compound(this._compound, {this.parent, required this.nestedDeclarations});

  @override
  String get usr => _compound.id;

  @override
  String get originalName => _compound.name;

  @override
  String get name => _compound.wrapperName;

  @override
  set name(String value) => _compound.wrapperName = value;

  /// Whether this compound declaration should be included in code generation.
  ///
  /// Defaults to `false`. Transitively referenced compounds that are not
  /// explicitly included are generated as stubs.
  bool get isIncluded => _compound.isIncluded;
  set isIncluded(bool value) => _compound.isIncluded = value;

  /// Whether extensions on this compound declaration are transitively included
  /// when [isIncluded] is `true`.
  ///
  /// Defaults to `true`.
  bool get includeExtensions => _compound.includeExtensions;
  set includeExtensions(bool value) => _compound.includeExtensions = value;

  void _acceptMembers(Visitor visitor, {Iterable<AstNode> extra = const []}) {
    visitor.visitAll(properties);
    visitor.visitAll(initializers);
    visitor.visitAll(methods);
    visitor.visitAll(extra);
    visitor.visitAll(nestedDeclarations);
  }
}

/// A Swift class declaration.
class SwiftClass extends Compound {
  SwiftClass(
    internal.ClassDeclaration super._compound, {
    super.parent,
    required super.nestedDeclarations,
  });

  @override
  void accept(Visitor visitor) {
    visitor.visitSwiftClass(this);
    _acceptMembers(visitor);
  }
}

/// A Swift struct declaration.
class Struct extends Compound {
  Struct(
    internal.StructDeclaration super._compound, {
    super.parent,
    required super.nestedDeclarations,
  });

  @override
  void accept(Visitor visitor) {
    visitor.visitStruct(this);
    _acceptMembers(visitor);
  }
}

/// A Swift enum declaration.
class EnumClass extends Compound {
  /// The cases belonging to this enum.
  late final List<EnumCase> cases = (_compound as internal.EnumDeclaration)
      .cases
      .map((c) => EnumCase(this, c))
      .toList();

  EnumClass(
    internal.EnumDeclaration super._compound, {
    super.parent,
    required super.nestedDeclarations,
  });

  @override
  void accept(Visitor visitor) {
    visitor.visitEnum(this);
    _acceptMembers(visitor, extra: cases);
  }
}

/// A Swift extension declaration.
class Extension extends AstNode {
  final internal.ExtensionDeclaration _extension;

  /// The [Compound] type that this extension extends.
  final Compound extendedType;

  /// Properties belonging to this extension.
  late final List<Property> properties = _extension.properties
      .map((p) => Property(this, p))
      .toList();

  /// Methods belonging to this extension.
  late final List<Method> methods = _extension.methods
      .map((m) => Method(this, m))
      .toList();

  /// Initializers belonging to this extension.
  late final List<Initializer> initializers = _extension.initializers
      .map((i) => Initializer(this, i))
      .toList();

  Extension(this._extension, {required this.extendedType});

  /// USR identifier for this extension declaration.
  String get usr => _extension.id;

  /// Whether this extension should be explicitly included in code generation.
  ///
  /// Defaults to `false`. Even when `false`, this extension is included if
  /// [extendedType]`.isIncluded` and [extendedType]`.includeExtensions` are
  /// both `true`.
  bool get isIncluded => _extension.isIncluded;
  set isIncluded(bool value) => _extension.isIncluded = value;

  @override
  void accept(Visitor visitor) {
    visitor.visitExtension(this);
    visitor.visitAll(properties);
    visitor.visitAll(initializers);
    visitor.visitAll(methods);
  }
}

/// A Swift global function declaration.
class Func extends DeclNode {
  final internal.GlobalFunctionDeclaration _func;

  /// The parameters of this function.
  late final List<Param> params = _func.params
      .map((p) => Param(this, p))
      .toList();

  Func(this._func);

  @override
  String get usr => _func.id;

  @override
  String get originalName => _func.name;

  @override
  String get name => _func.wrapperName;

  @override
  set name(String value) => _func.wrapperName = value;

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
class Global extends DeclNode {
  final internal.GlobalVariableDeclaration _global;

  Global(this._global);

  @override
  String get usr => _global.id;

  @override
  String get originalName => _global.name;

  @override
  String get name => _global.wrapperName;

  @override
  set name(String value) => _global.wrapperName = value;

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

/// A Swift method declaration on a [Compound] or [Extension].
class Method extends DeclNode {
  final internal.MethodDeclaration _method;

  /// The parent AST node containing this method (a [Compound] or [Extension]).
  final AstNode parent;

  /// The parameters of this method.
  late final List<Param> params = _method.params
      .map((p) => Param(this, p))
      .toList();

  Method(this.parent, this._method);

  @override
  String get usr => _method.id;

  @override
  String get originalName => _method.name;

  @override
  String get name => _method.wrapperName;

  @override
  set name(String value) => _method.wrapperName = value;

  /// Full selector-like Swift name including parameter labels.
  String get fullName => _method.fullName;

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

/// A Swift property declaration on a [Compound] or [Extension].
class Property extends DeclNode {
  final internal.PropertyDeclaration _property;

  /// The parent AST node containing this property (a [Compound] or
  /// [Extension]).
  final AstNode parent;

  Property(this.parent, this._property);

  @override
  String get usr => _property.id;

  @override
  String get originalName => _property.name;

  @override
  String get name => _property.wrapperName;

  @override
  set name(String value) => _property.wrapperName = value;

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

/// A Swift initializer declaration on a [Compound] or [Extension].
class Initializer extends DeclNode {
  final internal.InitializerDeclaration _initializer;

  /// The parent AST node containing this initializer (a [Compound] or
  /// [Extension]).
  final AstNode parent;

  /// The parameters of this initializer.
  late final List<Param> params = _initializer.params
      .map((p) => Param(this, p))
      .toList();

  Initializer(this.parent, this._initializer);

  @override
  String get usr => _initializer.id;

  @override
  String get originalName => _initializer.name;

  @override
  String get name => _initializer.wrapperName;

  @override
  set name(String value) => _initializer.wrapperName = value;

  /// Full selector-like Swift name including parameter labels.
  String get fullName => _initializer.fullName;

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
class EnumCase extends DeclNode {
  final internal.EnumCaseDeclaration _enumCase;

  /// The parent [EnumClass] containing this case.
  final EnumClass parent;

  /// The associated value parameters of this enum case.
  late final List<Param> params = _enumCase.params
      .map((p) => Param(this, p))
      .toList();

  EnumCase(this.parent, this._enumCase);

  @override
  String get usr => _enumCase.id;

  @override
  String get originalName => _enumCase.name;

  @override
  String get name => _enumCase.wrapperName;

  @override
  set name(String value) => _enumCase.wrapperName = value;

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
class Param extends NamedNode {
  final internal.Parameter _parameter;

  /// The parent AST node containing this parameter (a [Func], [Method],
  /// [Initializer], or [EnumCase]).
  final NamedNode parent;

  Param(this.parent, this._parameter);

  @override
  String get originalName => _parameter.name;

  @override
  String get name => _parameter.wrapperName;

  @override
  set name(String value) => _parameter.wrapperName = value;

  @override
  void accept(Visitor visitor) => visitor.visitParam(this);
}
