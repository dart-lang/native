// Copyright (c) 2024, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import '../ast/ast.dart';
import '../parser/utils.dart';
import 'transform_function.dart';
import 'transform_member.dart';
import 'transformer.dart';
import 'unique_namer.dart';
import 'utils.dart';

ClassDeclaration transformCompound(
  CompoundDeclaration originalCompound,
  UniqueNamer parentNamer,
  TransformationState state,
) {
  final isStub = state.stubs.contains(originalCompound);
  final compoundNamer = UniqueNamer.inCompound(originalCompound);

  final wrappedCompoundInstance = PropertyDeclaration(
    id: originalCompound.id.addIdSuffix('wrappedInstance'),
    name: compoundNamer.makeUnique('wrappedInstance'),
    source: originalCompound.source,
    availability: const [],
    type: originalCompound.asDeclaredType,
  );

  final transformedCompound = ClassDeclaration(
    id: originalCompound.id.addIdSuffix('wrapper'),
    name: parentNamer.makeUnique('${originalCompound.name}Wrapper'),
    source: originalCompound.source,
    availability: originalCompound.availability,
    hasObjCAnnotation: true,
    superClass: objectType,
    isWrapper: true,
    isStub: isStub,
    wrappedInstance: wrappedCompoundInstance,
    wrapperInitializer: buildWrapperInitializer(wrappedCompoundInstance),
  );

  state.map[originalCompound] = transformedCompound;

  transformedCompound.nestedDeclarations = originalCompound.nestedDeclarations
      .map(
        (nested) =>
            maybeTransformDeclaration(
                  nested,
                  compoundNamer,
                  state,
                  nested: true,
                )
                as InnerNestableDeclaration?,
      )
      .nonNulls
      .sortedById();
  transformedCompound.nestedDeclarations.fillNestingParents(
    transformedCompound,
  );

  if (!isStub) {
    final (properties, initializers, methods) = transformMembers(
      properties: originalCompound.properties,
      initializers: originalCompound.initializers,
      methods: originalCompound.methods,
      wrappedInstance: wrappedCompoundInstance,
      namer: parentNamer,
      state: state,
    );

    transformedCompound.properties = properties;
    transformedCompound.initializers = initializers;
    transformedCompound.methods = methods;

    final transformedSubscripts = originalCompound.subscripts
        .expand(
          (s) => transformSubscript(
            s,
            wrappedCompoundInstance,
            parentNamer,
            state,
          ),
        )
        .toList();

    transformedCompound.subscripts = transformedSubscripts
        .whereType<SubscriptDeclaration>()
        .toList();
    transformedCompound.methods.addAll(
      transformedSubscripts.whereType<MethodDeclaration>(),
    );
  }

  return transformedCompound;
}
