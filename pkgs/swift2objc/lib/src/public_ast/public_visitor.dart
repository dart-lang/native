// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'public_ast.dart';

/// Base class for AST visitors that inspect and transform Swift AST nodes.
///
/// Implementations can extend [Visitor] (calling [Visitor.base]) or use the
/// [Visitor] factory constructor to provide inline callbacks for specific
/// nodes.
abstract base class Visitor {
  const Visitor.base();

  /// Creates a [Visitor] that delegates visiting to the provided callbacks.
  ///
  /// If a specific compound callback ([classDecl], [struct], or [enumClass]) is
  /// provided, only that callback is invoked for matching nodes; otherwise
  /// [compound] is invoked as a fallback.
  const factory Visitor({
    void Function(Compound)? compound,
    void Function(ClassDecl)? classDecl,
    void Function(Struct)? struct,
    void Function(EnumClass)? enumClass,
    void Function(Extension)? extension,
    void Function(Func)? func,
    void Function(Global)? global,
    void Function(Typealias)? typealias,
    void Function(Method)? method,
    void Function(Property)? property,
    void Function(Initializer)? initializer,
    void Function(EnumCase)? enumCase,
    void Function(Param)? param,
  }) = _CallbackVisitor;

  void visitAll(Iterable<AstNode> nodes) {
    for (final node in nodes) {
      node.accept(this);
    }
  }

  void visitCompound(Compound node) {}
  void visitClassDecl(ClassDecl node) => visitCompound(node);
  void visitStruct(Struct node) => visitCompound(node);
  void visitEnum(EnumClass node) => visitCompound(node);
  void visitExtension(Extension node) {}
  void visitFunc(Func node) {}
  void visitGlobal(Global node) {}
  void visitTypealias(Typealias node) {}
  void visitMethod(Method node) {}
  void visitProperty(Property node) {}
  void visitInitializer(Initializer node) {}
  void visitEnumCase(EnumCase node) {}
  void visitParam(Param node) {}
}

final class _CallbackVisitor extends Visitor {
  final void Function(Compound)? _compound;
  final void Function(ClassDecl)? _classDecl;
  final void Function(Struct)? _struct;
  final void Function(EnumClass)? _enumClass;
  final void Function(Extension)? _extension;
  final void Function(Func)? _func;
  final void Function(Global)? _global;
  final void Function(Typealias)? _typealias;
  final void Function(Method)? _method;
  final void Function(Property)? _property;
  final void Function(Initializer)? _initializer;
  final void Function(EnumCase)? _enumCase;
  final void Function(Param)? _param;

  const _CallbackVisitor({
    void Function(Compound)? compound,
    void Function(ClassDecl)? classDecl,
    void Function(Struct)? struct,
    void Function(EnumClass)? enumClass,
    void Function(Extension)? extension,
    void Function(Func)? func,
    void Function(Global)? global,
    void Function(Typealias)? typealias,
    void Function(Method)? method,
    void Function(Property)? property,
    void Function(Initializer)? initializer,
    void Function(EnumCase)? enumCase,
    void Function(Param)? param,
  }) : _compound = compound,
       _classDecl = classDecl,
       _struct = struct,
       _enumClass = enumClass,
       _extension = extension,
       _func = func,
       _global = global,
       _typealias = typealias,
       _method = method,
       _property = property,
       _initializer = initializer,
       _enumCase = enumCase,
       _param = param,
       super.base();

  @override
  void visitCompound(Compound node) => _compound?.call(node);

  @override
  void visitClassDecl(ClassDecl node) => (_classDecl ?? _compound)?.call(node);

  @override
  void visitStruct(Struct node) => (_struct ?? _compound)?.call(node);

  @override
  void visitEnum(EnumClass node) => (_enumClass ?? _compound)?.call(node);

  @override
  void visitExtension(Extension node) => _extension?.call(node);

  @override
  void visitFunc(Func node) => _func?.call(node);

  @override
  void visitGlobal(Global node) => _global?.call(node);

  @override
  void visitTypealias(Typealias node) => _typealias?.call(node);

  @override
  void visitMethod(Method node) => _method?.call(node);

  @override
  void visitProperty(Property node) => _property?.call(node);

  @override
  void visitInitializer(Initializer node) => _initializer?.call(node);

  @override
  void visitEnumCase(EnumCase node) => _enumCase?.call(node);

  @override
  void visitParam(Param node) => _param?.call(node);
}
