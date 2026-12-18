// Copyright (c) 2024, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import '../ast/ast.dart';
import '../parser/utils.dart';
import 'transform_member.dart';
import 'transformer.dart';
import 'unique_namer.dart';

ExtensionDeclaration? transformExtension(
  ExtensionDeclaration extDecl,
  UniqueNamer parentNamer,
  TransformationState state,
) {
  final transformedTarget = transformDeclaration(
    extDecl.extendedType.declaration,
    parentNamer,
    state,
  );

  if (transformedTarget is! ClassDeclaration) return null;

  final wrappedInstance = transformedTarget.wrappedInstance;
  if (wrappedInstance == null) return null;

  final (properties, initializers, methods) = transformMembers(
    properties: extDecl.properties,
    initializers: extDecl.initializers,
    methods: extDecl.methods,
    subscripts: extDecl.subscripts,
    wrappedInstance: wrappedInstance,
    namer: parentNamer,
    // Avoid clashing with members that the wrapper class already has.
    subscriptNamer: UniqueNamer([
      ...transformedTarget.methods.map((m) => m.name),
      ...transformedTarget.properties.map((p) => p.name),
      ...extDecl.methods.map((m) => m.name),
      ...extDecl.properties.map((p) => p.name),
    ]),
    state: state,
    initializersAreConvenience: true,
  );

  final transformedExt = ExtensionDeclaration(
    id: extDecl.id.addIdSuffix('wrapper'),
    name: extDecl.name,
    source: extDecl.source,
    availability: extDecl.availability,
    extendedType: transformedTarget.asDeclaredType,
    methods: methods,
    properties: properties,
    initializers: initializers,
  );

  if (transformedExt.methods.isEmpty &&
      transformedExt.properties.isEmpty &&
      transformedExt.initializers.isEmpty) {
    return null;
  }

  state.map[extDecl] = transformedExt;
  return transformedExt;
}
