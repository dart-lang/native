// Copyright (c) 2024, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import '../ast/ast.dart';
import '../parser/utils.dart';
import 'transform_function.dart';
import 'transform_variable.dart';
import 'transformer.dart';
import 'unique_namer.dart';
import 'utils.dart';

ClassDeclaration? transformGlobals(
  Globals globals,
  UniqueNamer globalNamer,
  TransformationState state,
) {
  if (globals.variables.isEmpty && globals.functions.isEmpty) return null;

  final transformedProperties = globals.variables
      .map((variable) => transformGlobalVariable(variable, globalNamer, state))
      .nonNulls
      .toList();

  final transformedMethods = globals.functions
      .map((function) => transformGlobalFunction(function, globalNamer, state))
      .nonNulls
      .toList();

  if (transformedProperties.isEmpty && transformedMethods.isEmpty) {
    return null;
  }

  final transformedGlobals = ClassDeclaration(
    id: 'globals'.addIdSuffix('wrapper'),
    name: globalNamer.makeUnique('GlobalsWrapper'),
    source: null,
    availability: const [],
    hasObjCAnnotation: true,
    superClass: objectType,
    isWrapper: true,
  );

  transformedGlobals.properties = transformedProperties
      .removeWhereType<PropertyDeclaration>()
      .sortedById();

  transformedGlobals.methods = [
    ...transformedMethods,
    ...transformedProperties.removeWhereType<MethodDeclaration>(),
  ].sortedById();

  assert(transformedProperties.isEmpty);

  return transformedGlobals;
}
