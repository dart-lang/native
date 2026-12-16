// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';

import 'public_ast.dart';

/// A visitor that dumps all visited Swift AST nodes in a concise, greppable
/// format.
///
/// Output format examples:
/// ```text
/// SwiftClass(Vehicle, s:...)
/// Property(engine, SwiftClass(Vehicle, s:...))
/// Initializer(init:make:model, SwiftClass(Vehicle, s:...))
/// Method(displayInfo, SwiftClass(Vehicle, s:...))
/// Param(make, Initializer(init:make:model, SwiftClass(Vehicle, s:...)))
/// SwiftClass(Door, s:..., parent: SwiftClass(Garage, s:...))
/// EnumClass(MyEnum, s:...)
/// EnumCase(myCase, EnumClass(MyEnum, s:...))
/// Extension(MyClass, s:...-extension, SwiftClass(MyClass, s:...))
/// Func(openDoor, s:...)
/// Global(myGlobal, s:...)
/// ```
final class ApiDumperVisitor extends Visitor {
  final StringSink _sink;

  /// Creates an [ApiDumperVisitor] that writes to [sink] (defaults to
  /// [stdout]).
  ApiDumperVisitor([StringSink? sink]) : _sink = sink ?? stdout, super.base();

  /// Dumps all [nodes] and returns the formatted output string.
  static String dump(Iterable<AstNode> nodes) {
    final buffer = StringBuffer();
    final visitor = ApiDumperVisitor(buffer);
    visitor.visitAll(nodes);
    return buffer.toString();
  }

  static String _declString(DeclNode decl) =>
      '${decl.runtimeType}(${decl.originalName}, ${decl.usr})';

  static String _compoundString(Compound node) {
    final parent = node.parent;
    if (parent == null) {
      return _declString(node);
    }
    return '${node.runtimeType}(${node.originalName}, ${node.usr}, '
        'parent: ${_compoundString(parent)})';
  }

  static String _extensionString(Extension node) =>
      'Extension(${node.extendedType.originalName}, ${node.usr}, '
      '${_compoundString(node.extendedType)})';

  static String _memberParent(AstNode node) => switch (node) {
    final Compound c => _compoundString(c),
    final Extension e => _extensionString(e),
    final DeclNode d => _declString(d),
    _ => '${node.runtimeType}',
  };

  static String _methodString(Method node) =>
      'Method(${node.fullName}, ${_memberParent(node.parent)})';

  static String _initializerString(Initializer node) =>
      'Initializer(${node.fullName}, ${_memberParent(node.parent)})';

  static String _enumCaseString(EnumCase node) =>
      'EnumCase(${node.originalName}, ${_compoundString(node.parent)})';

  static String _paramParent(NamedNode node) => switch (node) {
    final Method m => _methodString(m),
    final Initializer i => _initializerString(i),
    final EnumCase c => _enumCaseString(c),
    final DeclNode d => _declString(d),
    _ => '${node.runtimeType}(${node.originalName})',
  };

  @override
  void visitSwiftClass(SwiftClass node) {
    _sink.writeln(_compoundString(node));
  }

  @override
  void visitStruct(Struct node) {
    _sink.writeln(_compoundString(node));
  }

  @override
  void visitEnum(EnumClass node) {
    _sink.writeln(_compoundString(node));
  }

  @override
  void visitExtension(Extension node) {
    _sink.writeln(_extensionString(node));
  }

  @override
  void visitFunc(Func node) {
    _sink.writeln(_declString(node));
  }

  @override
  void visitGlobal(Global node) {
    _sink.writeln(_declString(node));
  }

  @override
  void visitMethod(Method node) {
    _sink.writeln(_methodString(node));
  }

  @override
  void visitProperty(Property node) {
    _sink.writeln(
      'Property(${node.originalName}, ${_memberParent(node.parent)})',
    );
  }

  @override
  void visitInitializer(Initializer node) {
    _sink.writeln(_initializerString(node));
  }

  @override
  void visitEnumCase(EnumCase node) {
    _sink.writeln(_enumCaseString(node));
  }

  @override
  void visitParam(Param node) {
    _sink.writeln('Param(${node.originalName}, ${_paramParent(node.parent)})');
  }
}
