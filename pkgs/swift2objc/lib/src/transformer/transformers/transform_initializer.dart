// Copyright (c) 2024, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import '../../ast/_core/interfaces/declaration.dart';
import '../../ast/_core/shared/parameter.dart';
import '../../ast/_core/shared/referred_type.dart';
import '../../ast/declarations/compounds/class_declaration.dart';
import '../../ast/declarations/compounds/members/initializer_declaration.dart';
import '../../ast/declarations/compounds/members/method_declaration.dart';
import '../../ast/declarations/compounds/members/property_declaration.dart';
import '../_core/objc_selector.dart';
import '../_core/unique_namer.dart';
import '../transform.dart';
import 'transform_function.dart';
import 'transform_referred_type.dart';

Declaration transformInitializer(
  InitializerDeclaration originalInitializer,
  PropertyDeclaration wrappedClassInstance,
  ClassDeclaration owningWrapper,
  UniqueNamer globalNamer,
  TransformationState state, {
  bool isConvenience = false,
}) {
  final transformedParams = transformParams(
    originalInitializer.params,
    globalNamer,
    state,
  );

  if (originalInitializer.async) {
    final methodReturnType = transformReferredType(
      wrappedClassInstance.type,
      globalNamer,
      state,
    );

    return MethodDeclaration(
      id: originalInitializer.id,
      name: originalInitializer.wrapperName,
      source: originalInitializer.source,
      availability: originalInitializer.availability,
      returnType: originalInitializer.isFailable
          ? OptionalType(methodReturnType)
          : methodReturnType,
      params: transformedParams,
      hasObjCAnnotation: true,
      statements: _generateMethodStatements(
        originalInitializer,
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
    id: originalInitializer.id,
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
    wrappedClassInstance,
    transformedInitializer,
    isConvenience: isConvenience,
  );

  if (originalInitializer.wrapperName != 'init') {
    final selector = computeObjCMethodSelector(
      baseName: 'init',
      params: transformedParams,
      throws: originalInitializer.throws,
      async: false,
    );
    state.recordMemberRename(
      owningWrapper,
      selector,
      originalInitializer.wrapperName,
    );
  }

  return transformedInitializer;
}

List<String> _generateInitializerStatements(
  InitializerDeclaration originalInitializer,
  PropertyDeclaration wrappedClassInstance,
  InitializerDeclaration transformedInitializer, {
  bool isConvenience = false,
}) {
  final (instanceConstruction, localNamer) = _generateInstanceConstruction(
    originalInitializer,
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
  PropertyDeclaration wrappedClassInstance,
  ReferredType wrapperClass,
  List<Parameter> transformedParams,
) {
  final (instanceConstruction, localNamer) = _generateInstanceConstruction(
    originalInitializer,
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
  PropertyDeclaration wrappedClassInstance,
  List<Parameter> transformedParams,
) {
  final localNamer = UniqueNamer(
    transformedParams.map((p) => p.internalName ?? p.name),
  );
  final arguments = generateInvocationParams(
    originalInitializer.params,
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
