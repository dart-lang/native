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

/// Transforms a subscript into a `getValue` method, plus a `setValue` method
/// if it has a setter.
///
/// Every subscript is lowered to methods rather than an `@objc subscript`.
/// [methodNamer] makes the method names unique within the wrapper class, so
/// that two subscripts, or a subscript and an existing `getValue` member, never
/// produce the same ObjC selector. The getter and setter share a numeric
/// suffix (`getValue1` and `setValue1`).
List<MethodDeclaration> transformSubscript(
  SubscriptDeclaration originalSubscript,
  PropertyDeclaration wrappedClassInstance,
  UniqueNamer globalNamer,
  UniqueNamer methodNamer,
  TransformationState state,
) {
  final target = originalSubscript.isStatic
      ? wrappedClassInstance.type.swiftType
      : wrappedClassInstance.name;

  final getterName = methodNamer.makeUnique('getValue');
  final getter = _transformFunction(
    originalSubscript,
    globalNamer,
    state,
    id: originalSubscript.id.addIdSuffix('getValue'),
    wrapperMethodName: getterName,
    originalCallStatementGenerator: (arguments) => '$target[$arguments]',
  );
  if (!originalSubscript.hasSetter) return [getter];

  // Swift doesn't allow a subscript with a setter to be async or throwing.
  assert(!originalSubscript.throws && !originalSubscript.async);

  final arguments = generateInvocationParams(
    UniqueNamer(),
    originalSubscript.params,
    getter.params,
  );

  // The setter's value parameter must not clash with an index parameter that
  // is also called newValue.
  final newValueName = UniqueNamer([
    for (final p in getter.params) p.internalName ?? p.name,
  ]).makeUnique('newValue');
  final (newValue, _) = maybeUnwrapValue(getter.returnType, newValueName);

  final suffix = getterName.substring('getValue'.length);
  return [
    getter,
    MethodDeclaration(
      id: originalSubscript.id.addIdSuffix('setValue'),
      name: methodNamer.makeUnique('setValue$suffix'),
      source: originalSubscript.source,
      availability: originalSubscript.availability,
      returnType: voidType,
      params: [
        ...getter.params,
        Parameter(
          name: 'newValue',
          internalName: newValueName == 'newValue' ? null : newValueName,
          type: getter.returnType,
        ),
      ],
      hasObjCAnnotation: true,
      isStatic: originalSubscript.isStatic,
      statements: ['$target[$arguments] = $newValue'],
    ),
  ];
}

// -------------------------- Core Implementation --------------------------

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
