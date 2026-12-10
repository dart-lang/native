// Copyright (c) 2024, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import '../../ast/_core/interfaces/compound_declaration.dart';
import '../../ast/_core/interfaces/declaration.dart';
import '../../ast/_core/interfaces/nestable_declaration.dart';
import '../../ast/declarations/built_in/built_in_declaration.dart';
import '../../ast/declarations/compounds/class_declaration.dart';
import '../../ast/declarations/compounds/members/property_declaration.dart';
import '../../parser/_core/utils.dart';
import '../_core/unique_namer.dart';
import '../_core/utils.dart';
import '../transform.dart';
import 'transform_member.dart';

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

  final desiredName = originalCompound.wrapperName;
  final collides =
      desiredName == originalCompound.name ||
      parentNamer.isUsed(desiredName) ||
      state.originalTopLevelNames.contains(desiredName);
  final swiftWrapperName = parentNamer.makeUnique(
    collides ? '${originalCompound.name}Wrapper' : desiredName,
  );

  final transformedCompound = ClassDeclaration(
    id: originalCompound.id.addIdSuffix('wrapper'),
    name: swiftWrapperName,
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
  state.wrapperDartNames[transformedCompound] = desiredName;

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
      properties: originalCompound.properties
          .where((p) => p.isIncluded)
          .toList(),
      initializers: originalCompound.initializers
          .where((i) => i.isIncluded)
          .toList(),
      methods: originalCompound.methods.where((m) => m.isIncluded).toList(),
      wrappedInstance: wrappedCompoundInstance,
      owningWrapper: transformedCompound,
      memberNamer: compoundNamer,
      globalNamer: state.globalNamer,
      state: state,
    );

    transformedCompound.properties = properties;
    transformedCompound.initializers = initializers;
    transformedCompound.methods = methods;
  }

  return transformedCompound;
}
