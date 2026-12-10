// Copyright (c) 2024, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import '../../ast/_core/interfaces/function_declaration.dart';
import '../../ast/_core/shared/parameter.dart';
import '../../ast/_core/shared/referred_type.dart';
import '../../ast/declarations/built_in/built_in_declaration.dart';
import '../../ast/declarations/compounds/class_declaration.dart';
import '../../ast/declarations/compounds/members/method_declaration.dart';
import '../../ast/declarations/compounds/members/property_declaration.dart';
import '../../ast/declarations/globals/globals.dart';
import '../_core/objc_selector.dart';
import '../_core/unique_namer.dart';
import '../_core/utils.dart';
import '../transform.dart';
import 'const.dart';
import 'transform_referred_type.dart';

// The main difference between generating a wrapper method for a global function
// and a compound method is the way the original function/method is referenced.
// In compound method case, the original method is referenced through the
// wrapped class instance in the wrapper class. In global function case,
// it can be referenced directly since it's not a member of any entity.

MethodDeclaration? transformMethod(
  MethodDeclaration originalMethod,
  PropertyDeclaration wrappedClassInstance,
  UniqueNamer globalNamer,
  TransformationState state, {
  UniqueNamer? memberNamer,
}) {
  assert(!originalMethod.isOperator || memberNamer != null);
  if (disallowedMethods.contains(originalMethod.wrapperName)) {
    return null;
  }
  if (originalMethod.isOperator &&
      originalMethod.params.any((p) => p.type.sameAs(selfType))) {
    return null;
  }

  final wrapperMethodName = originalMethod.isOperator
      ? memberNamer!.makeUnique(originalMethod.wrapperName)
      : originalMethod.wrapperName;

  return _transformFunction(
    originalMethod,
    globalNamer,
    state,
    wrapperMethodName: wrapperMethodName,
    originalCallStatementGenerator: (arguments, transformedParams) {
      final methodSource = originalMethod.isStatic
          ? wrappedClassInstance.type.swiftType
          : wrappedClassInstance.name;

      if (originalMethod.isOperator) {
        final lhs =
            transformedParams[0].internalName ?? transformedParams[0].name;
        final rhs =
            transformedParams[1].internalName ?? transformedParams[1].name;
        return '$lhs.wrappedInstance ${originalMethod.name} '
            '$rhs.wrappedInstance';
      }

      return '$methodSource.${originalMethod.name}($arguments)';
    },
  );
}

MethodDeclaration transformGlobalFunction(
  GlobalFunctionDeclaration globalFunction,
  ClassDeclaration globalsWrapper,
  UniqueNamer globalNamer,
  TransformationState state,
) {
  final avoidsShadowing = state.originalTopLevelNames.contains(
    globalFunction.wrapperName,
  );
  final wrapperMethodName = globalNamer.makeUnique(
    avoidsShadowing
        ? '${globalFunction.name}Wrapper'
        : globalFunction.wrapperName,
  );

  final transformedMethod = _transformFunction(
    globalFunction,
    globalNamer,
    state,
    wrapperMethodName: wrapperMethodName,
    originalCallStatementGenerator: (arguments, _) =>
        '${globalFunction.name}($arguments)',
  );

  if (avoidsShadowing) {
    final selector = computeObjCMethodSelector(
      baseName: wrapperMethodName,
      params: transformedMethod.params,
      throws: transformedMethod.throws,
      async: transformedMethod.async,
    );
    state.recordMemberRename(
      globalsWrapper,
      selector,
      globalFunction.wrapperName,
    );
  }

  return transformedMethod;
}

// -------------------------- Core Implementation --------------------------

List<Parameter> transformParams(
  List<Parameter> originalParams,
  UniqueNamer globalNamer,
  TransformationState state,
) {
  final localParamNamer = UniqueNamer();
  return [
    for (var i = 0; i < originalParams.length; ++i)
      _transformParam(
        i,
        originalParams[i],
        localParamNamer,
        globalNamer,
        state,
      ),
  ];
}

Parameter _transformParam(
  int index,
  Parameter p,
  UniqueNamer localParamNamer,
  UniqueNamer globalNamer,
  TransformationState state,
) {
  final externalLabel = p.wrapperName.isEmpty ? '_' : p.wrapperName;
  String? internalName;
  if (externalLabel == '_') {
    internalName =
        p.internalName ??
        (p.name.isNotEmpty && p.name != '_' ? p.name : 'arg$index');
  } else if (p.internalName != null && p.internalName != externalLabel) {
    internalName = p.internalName;
  }

  final desiredLocal = internalName ?? externalLabel;
  final uniqueLocal = localParamNamer.makeUnique(desiredLocal);
  if (uniqueLocal != externalLabel) {
    internalName = uniqueLocal;
  } else {
    internalName = null;
  }

  return Parameter(
    name: externalLabel,
    internalName: internalName,
    type: transformReferredType(p.type, globalNamer, state),
  );
}

MethodDeclaration _transformFunction(
  FunctionDeclaration originalFunction,
  UniqueNamer globalNamer,
  TransformationState state, {
  required String wrapperMethodName,
  required String Function(String arguments, List<Parameter> transformedParams)
  originalCallStatementGenerator,
}) {
  final transformedParams = transformParams(
    originalFunction.params,
    globalNamer,
    state,
  );

  final localNamer = UniqueNamer(
    transformedParams.map((p) => p.internalName ?? p.name),
  );
  final resultName = localNamer.makeUnique('result');

  final (wrapperResult, type) = maybeWrapValue(
    originalFunction.returnType,
    resultName,
    globalNamer,
    state,
    shouldWrapPrimitives: originalFunction.throws,
  );

  final transformedMethod = MethodDeclaration(
    id: originalFunction.id,
    name: wrapperMethodName,
    source: originalFunction.source,
    availability: originalFunction.availability,
    returnType: type,
    params: transformedParams,
    hasObjCAnnotation: true,
    isStatic: originalFunction is MethodDeclaration
        ? originalFunction.isStatic
        : true,
    throws: originalFunction.throws,
    async: originalFunction.async,
  );

  transformedMethod.statements = _generateStatements(
    originalFunction,
    transformedMethod,
    resultName,
    wrapperResult,
    originalCallGenerator: originalCallStatementGenerator,
  );

  return transformedMethod;
}

String generateInvocationParams(
  List<Parameter> originalParams,
  List<Parameter> transformedParams,
) {
  assert(originalParams.length == transformedParams.length);

  final argumentsList = <String>[];
  for (var i = 0; i < originalParams.length; i++) {
    final originalParam = originalParams[i];
    final transformedParam = transformedParams[i];

    final transformedParamName =
        transformedParam.internalName ?? transformedParam.name;

    final (unwrappedParamValue, unwrappedType) = maybeUnwrapValue(
      transformedParam.type,
      transformedParamName,
    );

    assert(unwrappedType.sameAs(originalParam.type));
    final invocationValue = originalParam.type is InoutType
        ? '&$unwrappedParamValue'
        : unwrappedParamValue;

    argumentsList.add(
      originalParam.name.isEmpty || originalParam.name == '_'
          ? invocationValue
          : '${originalParam.name}: $invocationValue',
    );
  }
  return argumentsList.join(', ');
}

List<String> _generateStatements(
  FunctionDeclaration originalFunction,
  MethodDeclaration transformedMethod,
  String resultName,
  String wrappedResult, {
  required String Function(String arguments, List<Parameter> transformedParams)
  originalCallGenerator,
}) {
  final arguments = generateInvocationParams(
    originalFunction.params,
    transformedMethod.params,
  );

  var originalMethodCall = originalCallGenerator(
    arguments,
    transformedMethod.params,
  );

  if (transformedMethod.async) {
    originalMethodCall = 'await $originalMethodCall';
  }
  if (transformedMethod.throws) {
    originalMethodCall = 'try $originalMethodCall';
  }

  if (originalFunction.returnType.sameAs(transformedMethod.returnType)) {
    return ['return $originalMethodCall'];
  }

  if (originalFunction.returnType is GenericType) {
    throw UnimplementedError('Generic types are not implemented yet');
  }

  return ['let $resultName = $originalMethodCall', 'return $wrappedResult'];
}
