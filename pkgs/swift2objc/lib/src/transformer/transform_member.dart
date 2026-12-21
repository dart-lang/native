// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import '../ast/ast.dart';
import 'transform_function.dart';
import 'transform_initializer.dart';
import 'transform_variable.dart';
import 'transformer.dart';
import 'unique_namer.dart';
import 'utils.dart';

(
  List<PropertyDeclaration> properties,
  List<InitializerDeclaration> initializers,
  List<MethodDeclaration> methods,
)
transformMembers({
  required List<PropertyDeclaration> properties,
  required List<InitializerDeclaration> initializers,
  required List<MethodDeclaration> methods,
  required ClassDeclaration wrapper,
  required UniqueNamer namer,
  required TransformationState state,
  bool initializersAreConvenience = false,
}) {
  final wrappedInstance = wrapper.wrappedInstance;
  final transformedMethods = methods
      .map((m) => transformMethod(m, wrapper, namer, state))
      .nonNulls
      .toList();

  final transformedProperties = properties
      .map((p) => transformProperty(p, wrapper, namer, state))
      .nonNulls
      .toList();

  final transformedInitializers = wrappedInstance == null
      ? const <Declaration>[]
      : initializers
            .map(
              (i) => transformInitializer(
                i,
                wrappedInstance,
                namer,
                state,
                isConvenience: initializersAreConvenience,
              ),
            )
            .nonNulls
            .toList();

  final allTransformed = [
    ...transformedMethods,
    ...transformedProperties,
    ...transformedInitializers,
  ];

  return (
    allTransformed.whereType<PropertyDeclaration>().sortedById(),
    allTransformed.whereType<InitializerDeclaration>().sortedById(),
    allTransformed.whereType<MethodDeclaration>().sortedById(),
  );
}
