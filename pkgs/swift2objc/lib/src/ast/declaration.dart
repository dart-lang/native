// Copyright (c) 2024, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import '../config.dart';
import 'ast_node.dart';
import 'availability.dart';
import 'built_in_declaration.dart';
import 'nestable_declaration.dart';
import 'referred_type.dart';

/// A common interface for all Swift entities declarations.
abstract interface class Declaration implements AstNode, Availability {
  abstract final String id;
  abstract final String name;
  abstract final InputConfig? source;
  abstract final int? lineNumber;
}

extension AsDeclaredType<T extends Declaration> on T {
  DeclaredType<T> get asDeclaredType =>
      DeclaredType(id: id, declaration: this, typeParams: []);
}

extension DeclarationExtensions on Declaration {
  bool get isBuiltIn =>
      this is BuiltInDeclaration || source == builtInInputConfig;

  String get fullName {
    final parent = this is InnerNestableDeclaration
        ? (this as InnerNestableDeclaration).nestingParent
        : null;
    return parent != null ? '${parent.fullName}.$name' : name;
  }
}

extension SortById<T extends Declaration> on Iterable<T> {
  List<T> sortedById() => toList()
    ..sort((T a, T b) {
      // Sort by lineNumber ascending, with non-null before null, then by id.
      final aLine = a.lineNumber;
      final bLine = b.lineNumber;

      if (aLine != null && bLine != null) {
        final lineCompare = aLine.compareTo(bLine);
        if (lineCompare != 0) return lineCompare;
      } else if (aLine != null) {
        return -1;
      } else if (bLine != null) {
        return 1;
      }

      return a.id.compareTo(b.id);
    });
}
