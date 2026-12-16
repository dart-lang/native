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
  factory Visitor({
    void Function(SwiftClass) swiftClass,
    void Function(Struct) struct,
    void Function(EnumClass) enumClass,
    void Function(Extension) extension,
    void Function(Func) func,
    void Function(Global) global,
    void Function(Method) method,
    void Function(Property) property,
    void Function(Initializer) initializer,
    void Function(EnumCase) enumCase,
    void Function(Param) param,
  }) = _CallbackVisitor;

  void visitAll(Iterable<AstNode> nodes) {
    for (final node in nodes) {
      node.accept(this);
    }
  }

  void visitSwiftClass(SwiftClass node) {}
  void visitStruct(Struct node) {}
  void visitEnum(EnumClass node) {}
  void visitExtension(Extension node) {}
  void visitFunc(Func node) {}
  void visitGlobal(Global node) {}
  void visitMethod(Method node) {}
  void visitProperty(Property node) {}
  void visitInitializer(Initializer node) {}
  void visitEnumCase(EnumCase node) {}
  void visitParam(Param node) {}
}

final class _CallbackVisitor extends Visitor {
  final void Function(SwiftClass) _swiftClass;
  final void Function(Struct) _struct;
  final void Function(EnumClass) _enumClass;
  final void Function(Extension) _extension;
  final void Function(Func) _func;
  final void Function(Global) _global;
  final void Function(Method) _method;
  final void Function(Property) _property;
  final void Function(Initializer) _initializer;
  final void Function(EnumCase) _enumCase;
  final void Function(Param) _param;

  const _CallbackVisitor({
    void Function(SwiftClass) swiftClass = _defaultVisit,
    void Function(Struct) struct = _defaultVisit,
    void Function(EnumClass) enumClass = _defaultVisit,
    void Function(Extension) extension = _defaultVisit,
    void Function(Func) func = _defaultVisit,
    void Function(Global) global = _defaultVisit,
    void Function(Method) method = _defaultVisit,
    void Function(Property) property = _defaultVisit,
    void Function(Initializer) initializer = _defaultVisit,
    void Function(EnumCase) enumCase = _defaultVisit,
    void Function(Param) param = _defaultVisit,
  }) : _swiftClass = swiftClass,
       _struct = struct,
       _enumClass = enumClass,
       _extension = extension,
       _func = func,
       _global = global,
       _method = method,
       _property = property,
       _initializer = initializer,
       _enumCase = enumCase,
       _param = param,
       super.base();

  static void _defaultVisit(Object _) {}

  @override
  void visitSwiftClass(SwiftClass node) => _swiftClass(node);

  @override
  void visitStruct(Struct node) => _struct(node);

  @override
  void visitEnum(EnumClass node) => _enumClass(node);

  @override
  void visitExtension(Extension node) => _extension(node);

  @override
  void visitFunc(Func node) => _func(node);

  @override
  void visitGlobal(Global node) => _global(node);

  @override
  void visitMethod(Method node) => _method(node);

  @override
  void visitProperty(Property node) => _property(node);

  @override
  void visitInitializer(Initializer node) => _initializer(node);

  @override
  void visitEnumCase(EnumCase node) => _enumCase(node);

  @override
  void visitParam(Param node) => _param(node);
}
