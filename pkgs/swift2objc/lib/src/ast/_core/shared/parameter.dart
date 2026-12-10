// Copyright (c) 2024, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import '../../ast_node.dart';
import 'referred_type.dart';

/// Describes parameters of function-like entities (e.g methods).
class Parameter extends AstNode {
  String name;
  String wrapperName;
  String? internalName;
  ReferredType type;

  Parameter({
    required this.name,
    String? wrapperName,
    this.internalName,
    required this.type,
  }) : wrapperName = wrapperName ?? name;

  @override
  String toString() => '$name $internalName: $type';

  @override
  void visitChildren(Visitor visitor) {
    super.visitChildren(visitor);
    visitor.visit(type);
  }
}
