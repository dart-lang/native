// Copyright (c) 2024, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import '../ast/ast.dart';
import '../parser/utils.dart';
import 'const.dart';
import 'transform_referred_type.dart';
import 'transformer.dart';
import 'unique_namer.dart';
import 'utils.dart';

// The main difference between generating a wrapper method for a global function
// and a compound method is the way the original function/method is referenced.
// In compound method case, the original method is referenced through the
// wrapped class instance in the wrapper class. In global function case,
// it can be referenced directly since it's not a member of any entity.

MethodDeclaration? transformMethod(
  MethodDeclaration originalMethod,
  PropertyDeclaration wrappedClassInstance,
  UniqueNamer globalNamer,
  TransformationState state,
) {
  if (disallowedMethods.contains(originalMethod.name)) {
    return null;
  }
  if (originalMethod.isOperator &&
      originalMethod.params.any((p) => p.type.sameAs(selfType))) {
    return null;
  }

  final wrapperMethodName = originalMethod.isOperator
      ? globalNamer.makeUnique(originalMethod.name)
      : originalMethod.name;

  return _transformFunction(
    originalMethod,
    globalNamer,
    state,
    wrapperMethodName: wrapperMethodName,
    originalCallStatementGenerator: (arguments) {
      final methodSource = originalMethod.isStatic
          ? wrappedClassInstance.type.swiftType
          : wrappedClassInstance.name;

      if (originalMethod.isOperator) {
        final params = originalMethod.params;
        return '${params[0].internalName ?? params[0].name}.wrappedInstance '
            '${originalMethod.name} '
            '${params[1].internalName ?? params[1].name}.wrappedInstance';
      }

      return '$methodSource.${originalMethod.name}($arguments)';
    },
  );
}

MethodDeclaration transformGlobalFunction(
  GlobalFunctionDeclaration globalFunction,
  UniqueNamer globalNamer,
  TransformationState state,
) {
  return _transformFunction(
    globalFunction,
    globalNamer,
    state,
    wrapperMethodName: globalNamer.makeUnique('${globalFunction.name}Wrapper'),
    originalCallStatementGenerator: (arguments) =>
        '${globalFunction.name}($arguments)',
  );
}

/// Transforms a subscript.
///
/// A subscript that ObjC can represent (a single non-optional ObjC-compatible
/// index, not static, not throwing or async) stays a subscript. Any other
/// subscript becomes a `getValue` method, plus a `setValue` method if it has a
/// setter. `getValue` is generated the same way as any other method.
List<Declaration> transformSubscript(
  SubscriptDeclaration originalSubscript,
  PropertyDeclaration wrappedClassInstance,
  UniqueNamer globalNamer,
  TransformationState state,
) {
  final target = originalSubscript.isStatic
      ? wrappedClassInstance.type.swiftType
      : wrappedClassInstance.name;

  if (_isSubscriptRepresentable(originalSubscript)) {
    return [
      _transformRepresentableSubscript(
        originalSubscript,
        target,
        globalNamer,
        state,
      ),
    ];
  }

  final getter = _transformFunction(
    originalSubscript,
    globalNamer,
    state,
    id: originalSubscript.id.addIdSuffix('getValue'),
    wrapperMethodName: 'getValue',
    originalCallStatementGenerator: (arguments) => '$target[$arguments]',
  );
  if (!originalSubscript.hasSetter) return [getter];

  final arguments = generateInvocationParams(
    UniqueNamer(),
    originalSubscript.params,
    getter.params,
  );
  final (newValue, _) = maybeUnwrapValue(getter.returnType, 'newValue');
  var setterCall = '$target[$arguments] = $newValue';
  if (originalSubscript.async) setterCall = 'await $setterCall';
  if (originalSubscript.throws) setterCall = 'try $setterCall';

  final setter = MethodDeclaration(
    id: originalSubscript.id.addIdSuffix('setValue'),
    name: 'setValue',
    source: originalSubscript.source,
    availability: originalSubscript.availability,
    returnType: voidType,
    params: [
      ...getter.params,
      Parameter(name: 'newValue', internalName: null, type: getter.returnType),
    ],
    hasObjCAnnotation: true,
    isStatic: originalSubscript.isStatic,
    throws: originalSubscript.throws,
    async: originalSubscript.async,
    statements: [setterCall],
  );
  return [getter, setter];
}

// -------------------------- Core Implementation --------------------------

bool _isSubscriptRepresentable(SubscriptDeclaration subscript) {
  if (subscript.isStatic || subscript.throws || subscript.async) return false;
  if (subscript.params.length != 1) return false;
  final paramType = subscript.params.single.type;
  return paramType.sameAs(intType) ||
      (paramType.isObjCRepresentable && paramType is! OptionalType);
}

SubscriptDeclaration _transformRepresentableSubscript(
  SubscriptDeclaration originalSubscript,
  String target,
  UniqueNamer globalNamer,
  TransformationState state,
) {
  final originalParam = originalSubscript.params.single;
  final paramName =
      originalParam.internalName ??
      (originalParam.name == '_' ? 'index' : originalParam.name);
  final paramType = transformReferredType(
    originalParam.type,
    globalNamer,
    state,
  );
  final (index, _) = maybeUnwrapValue(paramType, paramName);

  final resultName = UniqueNamer().makeUnique('result');
  final (wrappedResult, returnType) = maybeWrapValue(
    originalSubscript.returnType,
    resultName,
    globalNamer,
    state,
  );
  final (newValue, _) = maybeUnwrapValue(returnType, 'newValue');

  return SubscriptDeclaration(
    id: originalSubscript.id,
    source: originalSubscript.source,
    lineNumber: originalSubscript.lineNumber,
    availability: originalSubscript.availability,
    returnType: returnType,
    params: [Parameter(name: '_', internalName: paramName, type: paramType)],
    hasObjCAnnotation: true,
    hasSetter: originalSubscript.hasSetter,
    statements: ['let $resultName = $target[$index]', 'return $wrappedResult'],
    setterStatements: ['$target[$index] = $newValue'],
  );
}

Parameter _transformParam(
  int index,
  Parameter p,
  UniqueNamer globalNamer,
  TransformationState state,
) => Parameter(
  name: p.name.isEmpty ? '_' : p.name,
  internalName: p.name.isEmpty && p.internalName == null
      ? 'arg$index'
      : p.internalName,
  type: transformReferredType(p.type, globalNamer, state),
);

MethodDeclaration _transformFunction(
  FunctionDeclaration originalFunction,
  UniqueNamer globalNamer,
  TransformationState state, {
  String? id,
  required String wrapperMethodName,
  required String Function(String arguments) originalCallStatementGenerator,
}) {
  final transformedParams = [
    for (var i = 0; i < originalFunction.params.length; ++i)
      _transformParam(i, originalFunction.params[i], globalNamer, state),
  ];

  final localNamer = UniqueNamer();
  final resultName = localNamer.makeUnique('result');

  final (wrapperResult, type) = maybeWrapValue(
    originalFunction.returnType,
    resultName,
    globalNamer,
    state,
    shouldWrapPrimitives: originalFunction.throws,
  );

  final transformedMethod = MethodDeclaration(
    id: id ?? originalFunction.id,
    name: wrapperMethodName,
    source: originalFunction.source,
    availability: originalFunction.availability,
    returnType: type,
    params: transformedParams,
    hasObjCAnnotation: true,
    isStatic: switch (originalFunction) {
      MethodDeclaration(:final isStatic) => isStatic,
      SubscriptDeclaration(:final isStatic) => isStatic,
      _ => true,
    },
    throws: originalFunction.throws,
    async: originalFunction.async,
  );

  transformedMethod.statements = _generateStatements(
    originalFunction,
    transformedMethod,
    globalNamer,
    localNamer,
    resultName,
    wrapperResult,
    state,
    originalCallGenerator: originalCallStatementGenerator,
  );

  return transformedMethod;
}

String generateInvocationParams(
  UniqueNamer localNamer,
  List<Parameter> originalParams,
  List<Parameter> transformedParams,
) {
  assert(originalParams.length == transformedParams.length);

  final argumentsList = <String>[];
  for (var i = 0; i < originalParams.length; i++) {
    final originalParam = originalParams[i];
    final transformedParam = transformedParams[i];

    final transformedParamName = localNamer.makeUnique(
      transformedParam.internalName ?? transformedParam.name,
    );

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
  UniqueNamer globalNamer,
  UniqueNamer localNamer,
  String resultName,
  String wrappedResult,
  TransformationState state, {
  required String Function(String arguments) originalCallGenerator,
}) {
  final arguments = generateInvocationParams(
    localNamer,
    originalFunction.params,
    transformedMethod.params,
  );

  var originalMethodCall = originalCallGenerator(arguments);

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
