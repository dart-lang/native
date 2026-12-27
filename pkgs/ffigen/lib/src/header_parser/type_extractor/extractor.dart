// Copyright (c) 2020, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

/// Extracts code_gen Type from type.
library;

import '../../code_generator.dart';
import '../../config_provider/config_types.dart';
import '../../context.dart';
import '../../strings.dart' as strings;
import '../clang_bindings/clang_bindings.g.dart' as clang_types;
import '../sub_parsers/classdecl_parser.dart';
import '../sub_parsers/compounddecl_parser.dart';
import '../sub_parsers/enumdecl_parser.dart';
import '../sub_parsers/function_type_param_parser.dart';
import '../sub_parsers/objc_block_parser.dart';
import '../sub_parsers/objcinterfacedecl_parser.dart';
import '../sub_parsers/objcprotocoldecl_parser.dart';
import '../sub_parsers/typedefdecl_parser.dart';
import '../type_extractor/cxtypekindmap.dart';
import '../utils.dart';

const _padding = '  ';

const maxRecursionDepth = 5;

/// Converts cxtype to a typestring code_generator can accept.
Type getCodeGenType(
  Context context,
  clang_types.CXType cxtype, {

  /// Cursor of the declaration, currently this is useful only to extract
  /// parameter names in function types.
  clang_types.CXCursor? originalCursor,
  bool supportNonInlineArray = false,
}) {
  context.logger.fine(
    '${_padding}getCodeGenType ${cxtype.completeStringRepr()}',
  );

  // Special case: Elaborated types just refer to another type.
  if (cxtype.kind == clang_types.CXTypeKind.CXType_Elaborated) {
    return getCodeGenType(context, clang.clang_Type_getNamedType(cxtype));
  }

  // Handle C++ templates like std::unique_ptr.
  if (context.config.cpp != null) {
    final numTemplateArgs = clang.clang_Type_getNumTemplateArguments(cxtype);
    if (numTemplateArgs >= 1) {
      final declCursor = clang.clang_getTypeDeclaration(cxtype);
      final isStdUniquePtr =
          declCursor.spelling() == 'unique_ptr' &&
          declCursor.usr().startsWith('c:@N@std@');
      if (isStdUniquePtr) {
        final spelling = cxtype.spelling();
        return _extractUniquePtrType(
          context,
          cxtype,
          numTemplateArgs,
          spelling,
        );
      }
    }
  }

  // These basic Objective C types skip the cache, and are conditional on the
  // language flag.
  if (context.config.objectiveC != null) {
    switch (cxtype.kind) {
      case clang_types.CXTypeKind.CXType_ObjCObjectPointer:
        final pt = clang.clang_getPointeeType(cxtype);
        final s = getCodeGenType(context, pt);
        if (s is ObjCInterface) {
          return s;
        }
        final numProtocols = clang.clang_Type_getNumObjCProtocolRefs(pt);
        if (numProtocols > 0) {
          final protocols = <ObjCProtocol>[];
          for (var i = 0; i < numProtocols; ++i) {
            final pdecl = clang.clang_Type_getObjCProtocolDecl(pt, i);
            final p = parseObjCProtocolDeclaration(context, pdecl);
            if (p != null) protocols.add(p);
          }
          if (protocols.isNotEmpty) {
            return ObjCObjectPointerWithProtocols(protocols);
          }
        }
        return PointerType(objCObjectType);
      case clang_types.CXTypeKind.CXType_ObjCTypeParam:
        final canonical = clang.clang_getCanonicalType(cxtype);
        if (clang.clang_equalTypes(canonical, cxtype) == 0) {
          return getCodeGenType(context, canonical);
        }
        return PointerType(objCObjectType);
      case clang_types.CXTypeKind.CXType_ObjCId:
      case clang_types.CXTypeKind.CXType_ObjCClass:
        return PointerType(objCObjectType);
      case clang_types.CXTypeKind.CXType_ObjCSel:
        return PointerType(objCSelType);
      case clang_types.CXTypeKind.CXType_BlockPointer:
        return parseObjCBlock(context, cxtype);
    }
  }

  // If the type has a declaration cursor, then use the BindingsIndex to break
  // any potential cycles, and dedupe the Type.
  final cursor = clang.clang_getTypeDeclaration(cxtype);
  if (cursor.kind != clang_types.CXCursorKind.CXCursor_NoDeclFound) {
    final type = _createTypeFromCursor(context, cxtype, cursor);
    if (type == null) {
      return UnimplementedType('${cxtype.kindSpelling()} not implemented');
    }
    _fillFromCursorIfNeeded(context, type, cursor);
    return type;
  }

  // If the type doesn't have a declaration cursor, then it's a basic type such
  // as int, or a simple derived type like a pointer, so doesn't need to be
  // cached.
  switch (cxtype.kind) {
    case clang_types.CXTypeKind.CXType_Pointer:
      final pt = clang.clang_getPointeeType(cxtype);
      final s = getCodeGenType(context, pt, originalCursor: originalCursor);

      // Replace Pointer<_Dart_Handle> with Handle.
      if (s is Struct && s.usr == strings.dartHandleUsr) {
        return HandleType();
      }
      return PointerType(s);
    case clang_types.CXTypeKind.CXType_FunctionProto:
      // Primarily used for function pointers.
      return _extractFromFunctionProto(context, cxtype, cursor: originalCursor);
    case clang_types.CXTypeKind.CXType_FunctionNoProto:
      // Primarily used for function types with zero arguments.
      return _extractFromFunctionProto(context, cxtype, cursor: originalCursor);
    case clang_types.CXTypeKind.CXType_ConstantArray:
      // Primarily used for constant array in struct members.
      final numElements = clang.clang_getNumElements(cxtype);
      final elementType = clang
          .clang_getArrayElementType(cxtype)
          .toCodeGenType(context, supportNonInlineArray: supportNonInlineArray);
      // Handle numElements being 0 as an incomplete array.
      return numElements == 0
          ? IncompleteArray(elementType)
          : ConstantArray(
              numElements,
              elementType,
              useArrayType: supportNonInlineArray,
            );
    case clang_types.CXTypeKind.CXType_IncompleteArray:
      // Primarily used for incomplete array in function parameters.
      return IncompleteArray(
        clang.clang_getArrayElementType(cxtype).toCodeGenType(context),
      );
    case clang_types.CXTypeKind.CXType_Bool:
      return BooleanType();
    case clang_types.CXTypeKind.CXType_Attributed:
    case clang_types.CXTypeKind.CXType_Unexposed:
      // Attributed types carry the type they modify; other unexposed types
      // (e.g. a using-declared C++ type) have none, so use the canonical type.
      var innerCxType = clang.clang_Type_getModifiedType(cxtype);
      if (innerCxType.kind == clang_types.CXTypeKind.CXType_Invalid) {
        final canonical = clang.clang_getCanonicalType(cxtype);
        // Recursion guard: a type that is already canonical (e.g. a dependent
        // template type) would otherwise resolve to itself forever.
        if (clang.clang_equalTypes(canonical, cxtype) == 0) {
          innerCxType = canonical;
        }
      }
      final innerType = getCodeGenType(
        context,
        innerCxType,
        originalCursor: originalCursor,
      );
      final isNullable =
          clang.clang_Type_getNullability(cxtype) ==
          clang_types.CXTypeNullabilityKind.CXTypeNullability_Nullable;
      return isNullable && ObjCNullable.isSupported(innerType)
          ? ObjCNullable(innerType)
          : innerType;
    default:
      var typeSpellKey = clang
          .clang_getTypeSpelling(cxtype)
          .toStringAndDispose();
      if (typeSpellKey.startsWith('const ')) {
        typeSpellKey = typeSpellKey.replaceFirst('const ', '');
      }
      final imported = context.config.importType(
        Declaration(usr: '', originalName: typeSpellKey),
      );
      if (imported != null) return ImportedType.fromPublic(imported);
      if (cxTypeKindToImportedTypes.containsKey(typeSpellKey)) {
        return cxTypeKindToImportedTypes[typeSpellKey]!;
      } else {
        context.logger.fine(
          'typedeclarationCursorVisitor: getCodeGenType: Type Not '
          'Implemented, ${cxtype.completeStringRepr()}',
        );
        return UnimplementedType('${cxtype.kindSpelling()} not implemented');
      }
  }
}

Type? _createTypeFromCursor(
  Context context,
  clang_types.CXType cxtype,
  clang_types.CXCursor cursor,
) {
  final logger = context.logger;
  final config = context.config;
  final usr = cursor.usr();
  final imported = context.config.importType(cursor.declaration());
  if (imported != null) return ImportedType.fromPublic(imported);
  switch (cxtype.kind) {
    case clang_types.CXTypeKind.CXType_Typedef:
      final spelling = clang.clang_getTypedefName(cxtype).toStringAndDispose();
      if (config.objectiveC != null) {
        switch (spelling) {
          case strings.objcBOOL:
            // Objective C's BOOL type can be either bool or signed char,
            // depending on the platform. We want to present a consistent API to
            // the user, and those two types are ABI compatible, so just return
            // bool regardless.
            return BooleanType();
          case strings.objcId:
          case strings.objcClass:
            return PointerType(objCObjectType);
          case strings.objcSel:
            return PointerType(objCSelType);
        }
      }
      final importedTypedef = context.config.importType(
        Declaration(usr: usr, originalName: spelling),
      );
      if (importedTypedef != null) {
        return ImportedType.fromPublic(importedTypedef);
      }
      // Get name from supported typedef name.
      if (suportedTypedefToSuportedNativeType.containsKey(spelling)) {
        logger.fine('  Type Mapped from supported typedef');
        return NativeType(suportedTypedefToSuportedNativeType[spelling]!);
      } else if (supportedTypedefToImportedType.containsKey(spelling)) {
        logger.fine('  Type Mapped from supported typedef');
        return supportedTypedefToImportedType[spelling]!;
      }

      final typealias = parseTypedefDeclaration(context, cursor);

      if (typealias.isAnonymous) {
        // Use underlying type if typealias couldn't be created or if the user
        // excluded this typedef.
        final ct = clang.clang_getTypedefDeclUnderlyingType(cursor);
        return getCodeGenType(context, ct);
      } else {
        return typealias;
      }
    case clang_types.CXTypeKind.CXType_Record:
      return _extractfromRecord(context, cxtype, cursor);
    case clang_types.CXTypeKind.CXType_Enum:
      final enumClass = parseEnumDeclaration(cursor, context);
      if (enumClass.isAnonymous) {
        return enumClass.nativeType;
      } else {
        return enumClass;
      }
    case clang_types.CXTypeKind.CXType_ObjCInterface:
    case clang_types.CXTypeKind.CXType_ObjCObject:
      return parseObjCInterfaceDeclaration(context, cursor);
    default:
      return UnimplementedType('Unknown type: ${cxtype.completeStringRepr()}');
  }
}

void _fillFromCursorIfNeeded(
  Context context,
  Type? type,
  clang_types.CXCursor cursor,
) {
  if (type == null) return;
  if (type is Compound) {
    fillCompoundMembersIfNeeded(type, cursor, context);
  } else if (type is ObjCInterface) {
    fillObjCInterfaceMethodsIfNeeded(context, type, cursor);
  }
}

Type? _extractfromRecord(
  Context context,
  clang_types.CXType cxtype,
  clang_types.CXCursor cursor,
) {
  final logger = context.logger;
  final config = context.config;
  logger.fine('${_padding}_extractfromRecord: ${cursor.completeStringRepr()}');

  final cursorKind = clang.clang_getCursorKind(cursor);

  final isClassOrStruct =
      cursorKind == clang_types.CXCursorKind.CXCursor_ClassDecl ||
      cursorKind == clang_types.CXCursorKind.CXCursor_StructDecl;

  if (config.cpp != null) {
    final seenCppClass = context.bindingsIndex.getSeenCppClass(cursor.usr());
    if (seenCppClass != null) return seenCppClass;

    final hasDefinition =
        clang.clang_Cursor_isNull(clang.clang_getCursorDefinition(cursor)) == 0;
    final isPodType = clang.clang_isPODType(cxtype) == 1;
    // Only non-POD records get the C++ class treatment; a POD record has a
    // layout the plain struct parser models correctly, so it is parsed as a
    // C struct below no matter which keyword declared it.
    if (isClassOrStruct && hasDefinition && !isPodType) {
      final cppClass = parseClassDeclaration(context, cursor);
      if (cppClass != null) return cppClass;
    }
  }

  final isUnion = cursorKind == clang_types.CXCursorKind.CXCursor_UnionDecl;
  if (isClassOrStruct || isUnion) {
    final imported = context.config.importType(cursor.declaration());
    if (imported != null) return ImportedType.fromPublic(imported);
    return isUnion
        ? parseUnionDeclaration(cursor, context)
        : parseStructDeclaration(cursor, context);
  }

  logger.fine(
    'typedeclarationCursorVisitor: _extractfromRecord: '
    'Not Implemented, ${cursor.completeStringRepr()}',
  );
  return UnimplementedType('${cxtype.kindSpelling()} not implemented');
}

Type _extractUniquePtrType(
  Context context,
  clang_types.CXType cxtype,
  int numTemplateArgs,
  String spelling,
) {
  final logger = context.logger;

  if (numTemplateArgs != 1) {
    logger.warning(
      'std::unique_ptr with a custom deleter is not supported '
      '($numTemplateArgs template args in "$spelling"). Skipping.',
    );
    return UnimplementedType('unique_ptr with custom deleter not supported');
  }

  final innerCXType = clang.clang_Type_getTemplateArgumentAsType(cxtype, 0);
  final innerType = getCodeGenType(context, innerCXType);

  if (innerType is CppClass) {
    logger.fine(
      '  unique_ptr<${innerType.originalName}> is an owned CppUniquePtrType',
    );
    return CppUniquePtrType(innerType);
  }

  logger.warning(
    'std::unique_ptr inner type is not a known C++ class '
    '(got ${innerType.runtimeType} from "$spelling"). Skipping.',
  );
  return UnimplementedType(
    'unique_ptr inner type is not a supported C++ class',
  );
}

// Used for function pointer arguments.
Type _extractFromFunctionProto(
  Context context,
  clang_types.CXType cxtype, {
  clang_types.CXCursor? cursor,
}) {
  final parameters = <Parameter>[];
  final totalArgs = clang.clang_getNumArgTypes(cxtype);
  for (var i = 0; i < totalArgs; i++) {
    final t = clang.clang_getArgType(cxtype, i);
    final pt = getCodeGenType(context, t);

    if (pt.isIncompleteCompound) {
      return UnimplementedType(
        'Incomplete Struct by value in function parameter.',
      );
    } else if (pt.baseType is UnimplementedType) {
      return UnimplementedType('Function parameter has an unsupported type.');
    }

    parameters.add(Parameter(name: '', type: pt, objCConsumed: false));
  }

  final functionType = FunctionType(
    parameters: parameters,
    returnType: clang.clang_getResultType(cxtype).toCodeGenType(context),
  );
  _parseAndMergeParamNames(context, functionType, cursor, maxRecursionDepth);
  return NativeFunc(functionType);
}

void _parseAndMergeParamNames(
  Context context,
  FunctionType functionType,
  clang_types.CXCursor? cursor,
  int recursionDepth,
) {
  if (cursor == null) {
    return;
  }
  if (recursionDepth == 0) {
    final cursorRepr = cursor.completeStringRepr();
    context.logger.warning(
      'Recursion depth exceeded when merging function parameters.'
      ' Last cursor encountered was $cursorRepr',
    );
    return;
  }

  final paramsInfo = parseFunctionPointerParamNames(cursor);
  functionType.addParameterNames(paramsInfo.paramNames);

  for (final param in functionType.parameters) {
    final paramRealType = param.type.typealiasType;
    final paramBaseType = paramRealType.baseType.typealiasType;
    if (paramBaseType is NativeFunc && param.originalName.isNotEmpty) {
      final paramFunctionType = paramBaseType.type;
      final paramCursor = paramsInfo.params[param.originalName];
      _parseAndMergeParamNames(
        context,
        paramFunctionType,
        paramCursor,
        recursionDepth - 1,
      );
    }
  }
}
