// Copyright (c) 2024, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import '../../ast/_core/interfaces/function_declaration.dart';
import '../../ast/_core/shared/parameter.dart';
import '../../ast/_core/shared/referred_type.dart';
import '../../ast/declarations/built_in/built_in_declaration.dart';
import '../../ast/declarations/compounds/members/method_declaration.dart';
import '../../ast/declarations/compounds/members/property_declaration.dart';
import '../../ast/declarations/globals/globals.dart';
import '../../parser/_core/utils.dart';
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

/// Returns the wrappers for [originalMethod]. There's more than one if it has
/// default param values. See [overloadParamLists].
List<MethodDeclaration> transformMethod(
  MethodDeclaration originalMethod,
  PropertyDeclaration wrappedClassInstance,
  UniqueNamer globalNamer,
  TransformationState state, {
  required List<MemberSignature> siblings,
}) {
  if (disallowedMethods.contains(originalMethod.name)) {
    return [];
  }
  if (originalMethod.isOperator &&
      originalMethod.params.any((p) => p.type.sameAs(selfType))) {
    return [];
  }

  final wrapperMethodName = originalMethod.isOperator
      ? globalNamer.makeUnique(originalMethod.name)
      : originalMethod.name;

  return _transformFunctionOverloads(
    originalMethod,
    globalNamer,
    state,
    siblings: siblings,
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

/// Returns the wrappers for [globalFunction]. There's more than one if it has
/// default param values. See [overloadParamLists].
List<MethodDeclaration> transformGlobalFunction(
  GlobalFunctionDeclaration globalFunction,
  UniqueNamer globalNamer,
  TransformationState state, {
  required List<MemberSignature> siblings,
}) {
  return _transformFunctionOverloads(
    globalFunction,
    globalNamer,
    state,
    siblings: siblings,
    wrapperMethodName: globalNamer.makeUnique('${globalFunction.name}Wrapper'),
    originalCallStatementGenerator: (arguments) =>
        '${globalFunction.name}($arguments)',
  );
}

// -------------------------- Core Implementation --------------------------

/// The name and params of a function, or of a property, which has no params.
typedef MemberSignature = ({String name, List<Parameter> params});

/// Returns the parameter lists of the wrappers to generate for a function.
///
/// ObjC doesn't support default parameter values, so for a function with N
/// omittable params we generate up to N + 1 overloads, omitting one more of
/// them in each overload, starting from the last. Named params can be omitted
/// in any combination, but supporting all of them would take 2^N overloads.
///
/// The wrappers don't pass the omitted params to the original function, so
/// their default values are evaluated by Swift as usual.
///
/// [siblings] are the functions and properties that are wrapped alongside the
/// function, including the function itself. An overload is skipped if any of
/// the other siblings could also be called with its argument labels. It would
/// clash with that sibling's wrapper, and the call to the original function
/// would be ambiguous or would call that sibling instead.
List<List<Parameter>> overloadParamLists(
  String name,
  List<Parameter> params,
  List<MemberSignature> siblings,
) {
  final omittable = [
    for (var i = 0; i < params.length; ++i)
      if (_isOmittable(params, i)) i,
  ];
  final paramLists = [params];
  for (var n = 1; n <= omittable.length; ++n) {
    final omitted = omittable.sublist(omittable.length - n);
    final overload = [
      for (var i = 0; i < params.length; ++i)
        if (!omitted.contains(i)) params[i],
    ];
    final labels = overload.map(_label).toList();
    final callableSiblings = siblings.where(
      (s) => s.name == name && _isCallableWith(s.params, labels),
    );
    // The function itself is always callable with the overload's labels.
    if (callableSiblings.length == 1) paramLists.add(overload);
  }
  return paramLists;
}

/// The id of the wrapper at [index] in the result of [overloadParamLists].
String overloadId(String id, int index) =>
    index == 0 ? id : id.addIdSuffix('overload$index');

bool _isUnnamed(Parameter p) => p.name.isEmpty || p.name == '_';

String _label(Parameter p) => _isUnnamed(p) ? '_' : p.name;

// Whether a function with [params] can be called with these argument [labels],
// by omitting params that have default values.
bool _isCallableWith(List<Parameter> params, List<String> labels) {
  if (params.isEmpty) return labels.isEmpty;
  final [first, ...rest] = params;
  if (labels.isNotEmpty &&
      labels.first == _label(first) &&
      _isCallableWith(rest, labels.sublist(1))) {
    return true;
  }
  return first.hasDefaultValue && _isCallableWith(rest, labels);
}

// An unnamed param can't be omitted if it's followed by an unnamed param that
// doesn't have a default value, because Swift would match the argument to the
// first of them.
bool _isOmittable(List<Parameter> params, int index) {
  final param = params[index];
  if (!param.hasDefaultValue) return false;
  if (!_isUnnamed(param)) return true;
  return !params
      .skip(index + 1)
      .any((p) => _isUnnamed(p) && !p.hasDefaultValue);
}

List<MethodDeclaration> _transformFunctionOverloads(
  FunctionDeclaration originalFunction,
  UniqueNamer globalNamer,
  TransformationState state, {
  required List<MemberSignature> siblings,
  required String wrapperMethodName,
  required String Function(String arguments) originalCallStatementGenerator,
}) {
  final paramLists = overloadParamLists(
    originalFunction.name,
    originalFunction.params,
    siblings,
  );
  return [
    for (final (i, params) in paramLists.indexed)
      _transformFunction(
        originalFunction,
        params,
        globalNamer,
        state,
        id: overloadId(originalFunction.id, i),
        wrapperMethodName: wrapperMethodName,
        originalCallStatementGenerator: originalCallStatementGenerator,
      ),
  ];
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
  List<Parameter> originalParams,
  UniqueNamer globalNamer,
  TransformationState state, {
  required String id,
  required String wrapperMethodName,
  required String Function(String arguments) originalCallStatementGenerator,
}) {
  final transformedParams = [
    for (var i = 0; i < originalParams.length; ++i)
      _transformParam(i, originalParams[i], globalNamer, state),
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
    id: id,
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
    originalParams,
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
  List<Parameter> originalParams,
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
    originalParams,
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
