// Copyright (c) 2024, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import '../ast/ast.dart';
import 'primitive_wrappers.dart';
import 'transformer.dart';
import 'unique_namer.dart';
import 'utils.dart';

// TODO(https://github.com/dart-lang/native/issues/1358): Refactor this as a
// transformer or visitor.

/// Replaces Swift's `Self` type with [enclosingType] if one is available.
ReferredType resolveSelfType(ReferredType type, ReferredType? enclosingType) {
  if (enclosingType == null) return type;

  if (type is DeclaredType) {
    if (type.sameAs(selfType)) return enclosingType;
    if (type.typeParams.isEmpty) return type;
    var changed = false;
    final typeParams = <ReferredType>[];
    for (final typeParam in type.typeParams) {
      final resolved = resolveSelfType(typeParam, enclosingType);
      changed |= !identical(resolved, typeParam);
      typeParams.add(resolved);
    }
    return changed
        ? DeclaredType(
            id: type.id,
            declaration: type.declaration,
            typeParams: typeParams,
          )
        : type;
  } else if (type is OptionalType) {
    final child = resolveSelfType(type.child, enclosingType);
    return identical(child, type.child) ? type : OptionalType(child);
  } else if (type is InoutType) {
    final child = resolveSelfType(type.child, enclosingType);
    return identical(child, type.child) ? type : InoutType(child);
  } else if (type is TupleType) {
    var changed = false;
    final elements = <TupleElement>[];
    for (final element in type.elements) {
      final resolved = resolveSelfType(element.type, enclosingType);
      changed |= !identical(resolved, element.type);
      elements.add(TupleElement(label: element.label, type: resolved));
    }
    return changed ? TupleType(elements) : type;
  }
  return type;
}

ReferredType transformReferredType(
  ReferredType type,
  UniqueNamer globalNamer,
  TransformationState state, {
  ReferredType? enclosingType,
}) {
  type = resolveSelfType(type, enclosingType);
  if (type is OptionalType) {
    final (wrappedChildType, childIsPrimitive) = maybeGetPrimitiveWrapper(
      type.child,
      true,
      state,
    );
    if (childIsPrimitive) {
      return OptionalType(wrappedChildType);
    }
  }

  if (type is InoutType) {
    final (wrappedPrimitive, hasWrappedPrimitive) = maybeGetPrimitiveWrapper(
      type.child,
      true,
      state,
    );
    if (hasWrappedPrimitive) {
      return InoutType(wrappedPrimitive);
    }
    return InoutType(
      transformReferredType(
        type.child,
        globalNamer,
        state,
        enclosingType: enclosingType,
      ),
    );
  }

  if (type.isObjCRepresentable) return type;

  if (type is TupleType) {
    return _transformTupleType(
      type,
      globalNamer,
      state,
      enclosingType: enclosingType,
    );
  } else if (type is GenericType) {
    throw UnimplementedError('Generic types are not supported yet');
  } else if (type is DeclaredType) {
    final decl = type.declaration;
    if (decl is TypealiasDeclaration) {
      return transformReferredType(
        decl.target,
        globalNamer,
        state,
        enclosingType: enclosingType,
      );
    }
    return transformDeclaration(decl, globalNamer, state).asDeclaredType;
  } else if (type is OptionalType) {
    return OptionalType(
      transformReferredType(
        type.child,
        globalNamer,
        state,
        enclosingType: enclosingType,
      ),
    );
  } else {
    throw UnimplementedError('Unknown type: $type');
  }
}

DeclaredType _transformTupleType(
  TupleType tupleType,
  UniqueNamer globalNamer,
  TransformationState state, {
  ReferredType? enclosingType,
}) {
  final signature = tupleType.swiftType;

  if (state.tupleWrappers.containsKey(signature)) {
    return state.tupleWrappers[signature]!.asDeclaredType;
  }

  final className = _generateTupleClassName(tupleType, globalNamer, state);

  final wrapperClass = _generateTupleWrapperClass(
    tupleType,
    className,
    globalNamer,
    state,
    enclosingType: enclosingType,
  );

  return wrapperClass.asDeclaredType;
}

String _generateTupleClassName(
  TupleType tuple,
  UniqueNamer globalNamer,
  TransformationState state,
) {
  final parts = <String>[];

  for (var i = 0; i < tuple.elements.length; i++) {
    final element = tuple.elements[i];
    if (element.label != null) {
      parts.add('${element.label}_${_sanitizeTypeName(element.type)}');
    } else {
      parts.add(_sanitizeTypeName(element.type));
    }
  }

  return globalNamer.makeUnique('Tuple_${parts.join('_')}');
}

String _sanitizeTypeName(ReferredType type) {
  return type.swiftType
      .replaceAll('<', '_')
      .replaceAll('?', 'Optional')
      .replaceAll('[', 'Array_')
      .replaceAll(RegExp(r'[^\w]'), '');
}

ClassDeclaration _generateTupleWrapperClass(
  TupleType tupleType,
  String className,
  UniqueNamer globalNamer,
  TransformationState state, {
  ReferredType? enclosingType,
}) {
  final wrappedInstanceProperty = PropertyDeclaration(
    id: 'tuple_${className}_wrappedInstance',
    name: 'wrappedInstance',
    source: null,
    availability: const [],
    type: tupleType,
    hasSetter: false,
    isConstant: false,
    hasObjCAnnotation: false,
    isStatic: false,
    throws: false,
    async: false,
    unowned: false,
    lazy: false,
    weak: false,
  );

  final wrapperClass = ClassDeclaration(
    id: 'tuple_wrapper_$className',
    name: className,
    source: null,
    availability: const [],
    superClass: objectType,
    wrappedInstance: wrappedInstanceProperty,
    wrapperInitializer: buildWrapperInitializer(wrappedInstanceProperty),
    hasObjCAnnotation: true,
  );

  state.tupleWrappers[tupleType.swiftType] = wrapperClass;

  final properties = <PropertyDeclaration>[];

  for (var i = 0; i < tupleType.elements.length; i++) {
    final element = tupleType.elements[i];
    final propertyName = element.label ?? '_$i';

    final transformedType = transformReferredType(
      element.type,
      globalNamer,
      state,
      enclosingType: enclosingType,
    );

    final property = PropertyDeclaration(
      id: 'tuple_${className}_$propertyName',
      name: propertyName,
      source: null,
      availability: const [],
      type: transformedType,
      hasSetter: true,
      isConstant: false,
      hasObjCAnnotation: true,
      isStatic: false,
      throws: false,
      async: false,
      unowned: false,
      lazy: false,
      weak: false,
    );

    final accessor = element.label != null
        ? 'wrappedInstance.${element.label}'
        : 'wrappedInstance.$i';

    final (wrappedValue, _) = maybeWrapValue(
      element.type,
      accessor,
      globalNamer,
      state,
      enclosingType: enclosingType,
    );

    property.getter = PropertyStatements([wrappedValue]);

    final (unwrappedValue, _) = maybeUnwrapValue(transformedType, 'newValue');
    property.setter = PropertyStatements(['$accessor = $unwrappedValue']);

    properties.add(property);
  }

  wrapperClass.properties = properties;

  return wrapperClass;
}
