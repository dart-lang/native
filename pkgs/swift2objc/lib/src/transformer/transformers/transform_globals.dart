// Copyright (c) 2024, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import '../../ast/declarations/built_in/built_in_declaration.dart';
import '../../ast/declarations/compounds/class_declaration.dart';
import '../../ast/declarations/compounds/members/method_declaration.dart';
import '../../ast/declarations/compounds/members/property_declaration.dart';
import '../../ast/declarations/globals/globals.dart';
import '../../parser/_core/utils.dart';
import '../_core/unique_namer.dart';
import '../_core/utils.dart';
import '../transform.dart';
import 'transform_function.dart';
import 'transform_variable.dart';

ClassDeclaration? transformGlobals(
  Globals globals,
  UniqueNamer globalNamer,
  TransformationState state,
) {
  if (globals.variables.isEmpty && globals.functions.isEmpty) return null;

  final transformedGlobals = ClassDeclaration(
    id: 'globals'.addIdSuffix('wrapper'),
    name: globalNamer.makeUnique('GlobalsWrapper'),
    source: null,
    availability: const [],
    hasObjCAnnotation: true,
    superClass: objectType,
    isWrapper: true,
  );

  final transformedProperties = globals.variables
      .map((variable) => transformGlobalVariable(variable, globalNamer, state))
      .toList();

  // The overloads generated for default param values mustn't clash with any
  // of the other functions.
  final siblings = <MemberSignature>[
    for (final f in globals.functions) (name: f.name, params: f.params),
  ];

  final transformedMethods = globals.functions
      .expand(
        (function) => transformGlobalFunction(
          function,
          globalNamer,
          state,
          siblings: siblings,
        ),
      )
      .toList();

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
