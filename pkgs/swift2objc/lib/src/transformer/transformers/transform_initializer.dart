// Copyright (c) 2024, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import '../../ast/_core/interfaces/declaration.dart';
import '../../ast/_core/shared/parameter.dart';
import '../../ast/_core/shared/referred_type.dart';
import '../../ast/declarations/compounds/members/initializer_declaration.dart';
import '../../ast/declarations/compounds/members/method_declaration.dart';
import '../../ast/declarations/compounds/members/property_declaration.dart';
import '../_core/unique_namer.dart';
import '../transform.dart';
import 'transform_function.dart';
import 'transform_referred_type.dart';

/// Returns the wrappers for [originalInitializer]. There's more than one if it
/// has default param values. See [overloadParamLists].
List<Declaration> transformInitializer(
  InitializerDeclaration originalInitializer,
  PropertyDeclaration wrappedClassInstance,
  UniqueNamer globalNamer,
  TransformationState state, {
  required List<MemberSignature> siblings,
  bool isConvenience = false,
}) {
  final paramLists = overloadParamLists(
    'init',
    originalInitializer.params,
    siblings,
  );
  return [
    for (final (i, params) in paramLists.indexed)
      _transformInitializer(
        originalInitializer,
        params,
        wrappedClassInstance,
        globalNamer,
        state,
        id: overloadId(originalInitializer.id, i),
        isConvenience: isConvenience,
      ),
  ];
}

Declaration _transformInitializer(
  InitializerDeclaration originalInitializer,
  List<Parameter> originalParams,
  PropertyDeclaration wrappedClassInstance,
  UniqueNamer globalNamer,
  TransformationState state, {
  required String id,
  required bool isConvenience,
}) {
  final transformedParams = originalParams
      .map(
        (param) => Parameter(
          name: param.name,
          internalName: param.internalName,
          type: transformReferredType(param.type, globalNamer, state),
        ),
      )
      .toList();

  if (originalInitializer.async) {
    final methodReturnType = transformReferredType(
      wrappedClassInstance.type,
      globalNamer,
      state,
    );

    return MethodDeclaration(
      id: id,
      name: '${originalInitializer.name}Wrapper',
      source: originalInitializer.source,
      availability: originalInitializer.availability,
      returnType: originalInitializer.isFailable
          ? OptionalType(methodReturnType)
          : methodReturnType,
      params: transformedParams,
      hasObjCAnnotation: true,
      statements: _generateMethodStatements(
        originalInitializer,
        originalParams,
        wrappedClassInstance,
        methodReturnType,
        transformedParams,
      ),
      throws: originalInitializer.throws,
      async: originalInitializer.async,
      isStatic: true,
    );
  }

  final transformedInitializer = InitializerDeclaration(
    id: id,
    source: originalInitializer.source,
    availability: originalInitializer.availability,
    params: transformedParams,
    hasObjCAnnotation: true,
    isFailable: originalInitializer.isFailable,
    throws: originalInitializer.throws,
    async: originalInitializer.async,
    // Because the wrapper class extends NSObject that has an initializer with
    // no parameters. If we make a similar parameterless initializer we need
    // to add `override` keyword.
    isOverriding: transformedParams.isEmpty,
  );

  transformedInitializer.statements = _generateInitializerStatements(
    originalInitializer,
    originalParams,
    wrappedClassInstance,
    transformedInitializer,
    isConvenience: isConvenience,
  );

  return transformedInitializer;
}

List<String> _generateInitializerStatements(
  InitializerDeclaration originalInitializer,
  List<Parameter> originalParams,
  PropertyDeclaration wrappedClassInstance,
  InitializerDeclaration transformedInitializer, {
  bool isConvenience = false,
}) {
  final (instanceConstruction, localNamer) = _generateInstanceConstruction(
    originalInitializer,
    originalParams,
    wrappedClassInstance,
    transformedInitializer.params,
  );
  if (isConvenience) {
    if (originalInitializer.isFailable) {
      final instance = localNamer.makeUnique('instance');
      return [
        'if let $instance = $instanceConstruction {',
        '  self.init($instance)',
        '} else {',
        '  return nil',
        '}',
      ];
    } else {
      return ['self.init($instanceConstruction)'];
    }
  }
  if (originalInitializer.isFailable) {
    final instance = localNamer.makeUnique('instance');
    return [
      'if let $instance = $instanceConstruction {',
      '  ${wrappedClassInstance.name} = $instance',
      '} else {',
      '  return nil',
      '}',
    ];
  } else {
    return ['${wrappedClassInstance.name} = $instanceConstruction'];
  }
}

List<String> _generateMethodStatements(
  InitializerDeclaration originalInitializer,
  List<Parameter> originalParams,
  PropertyDeclaration wrappedClassInstance,
  ReferredType wrapperClass,
  List<Parameter> transformedParams,
) {
  final (instanceConstruction, localNamer) = _generateInstanceConstruction(
    originalInitializer,
    originalParams,
    wrappedClassInstance,
    transformedParams,
  );
  final instance = localNamer.makeUnique('instance');
  if (originalInitializer.isFailable) {
    return [
      'if let $instance = $instanceConstruction {',
      '  return ${wrapperClass.swiftType}($instance)',
      '} else {',
      '  return nil',
      '}',
    ];
  } else {
    return [
      'let $instance = $instanceConstruction',
      'return ${wrapperClass.swiftType}($instance)',
    ];
  }
}

(String, UniqueNamer) _generateInstanceConstruction(
  InitializerDeclaration originalInitializer,
  List<Parameter> originalParams,
  PropertyDeclaration wrappedClassInstance,
  List<Parameter> transformedParams,
) {
  final localNamer = UniqueNamer();
  final arguments = generateInvocationParams(
    localNamer,
    originalParams,
    transformedParams,
  );
  var instanceConstruction =
      '${wrappedClassInstance.type.swiftType}($arguments)';
  if (originalInitializer.async) {
    instanceConstruction = 'await $instanceConstruction';
  }
  if (originalInitializer.throws) {
    instanceConstruction = 'try $instanceConstruction';
  }
  return (instanceConstruction, localNamer);
}
