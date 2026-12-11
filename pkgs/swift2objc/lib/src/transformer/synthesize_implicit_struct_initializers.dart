// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import '../ast/ast.dart';
import '../parser/utils.dart';
import 'utils.dart';

/// Synthesizes Swift's implicit memberwise initializer for structs that do not
/// declare any explicit initializers.
class SynthesizeImplicitStructInitializersVisitation extends Visitation {
  @override
  void visitStructDeclaration(StructDeclaration node) {
    // Visit children first so nested structs inside built-in structs or structs
    // with explicit initializers are still processed.
    node.visitChildren(visitor);

    if (node.isBuiltIn || node.initializers.isNotEmpty) return;

    final storedProperties = node.properties
        .where((prop) => !prop.isStatic && !prop.hasExplicitGetter)
        .sortedById();

    if (storedProperties.isEmpty) return;

    final implicitInit = InitializerDeclaration(
      id: node.id.addIdSuffix('implicit_init'),
      source: node.source,
      availability: node.availability,
      params: storedProperties
          .map(
            (prop) =>
                Parameter(name: prop.name, internalName: null, type: prop.type),
          )
          .toList(),
      hasObjCAnnotation: true,
      isOverriding: false,
      throws: false,
      async: false,
      isFailable: false,
    );

    node.initializers = [implicitInit];
  }
}
