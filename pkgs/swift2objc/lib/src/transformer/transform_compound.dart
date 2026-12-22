// Copyright (c) 2024, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import '../ast/ast.dart';
import '../parser/utils.dart';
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

  final wrappedType = originalCompound.asDeclaredType;
  final wrappedCompoundInstance = PropertyDeclaration(
    id: originalCompound.id.addIdSuffix('wrappedInstance'),
    name: compoundNamer.makeUnique('wrappedInstance'),
    source: originalCompound.source,
    availability: const [],
    type: wrappedType,
  );

  // Backtick-escaped identifiers can be parsed as metatypes in expression
  // position, so refer to them through a private typealias instead.
  final wrappedTypeAliasName = wrappedType.swiftType.contains('`')
      ? compoundNamer.makeUnique('_Wrapped')
      : null;

  final transformedCompound = ClassDeclaration(
    id: originalCompound.id.addIdSuffix('wrapper'),
    name: parentNamer.makeUnique(
      '${stripBackticks(originalCompound.name)}Wrapper',
    ),
    source: originalCompound.source,
    availability: originalCompound.availability,
    hasObjCAnnotation: true,
    superClass: objectType,
    isWrapper: true,
    isStub: isStub,
    wrappedInstance: wrappedCompoundInstance,
    wrapperInitializer: buildWrapperInitializer(wrappedCompoundInstance),
    wrappedTypeAliasName: wrappedTypeAliasName,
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
  }

  return transformedCompound;
}
