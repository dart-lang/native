// Copyright (c) 2024, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import '../ast/_core/interfaces/compound_declaration.dart';
import '../ast/_core/interfaces/declaration.dart';
import '../ast/_core/interfaces/nestable_declaration.dart';
import '../ast/declarations/built_in/built_in_declaration.dart';
import '../ast/declarations/compounds/class_declaration.dart';
import '../ast/declarations/compounds/enum_declaration.dart';
import '../ast/declarations/compounds/extension_declaration.dart';
import '../ast/declarations/compounds/struct_declaration.dart';
import '../ast/declarations/globals/globals.dart';
import '../ast/declarations/typealias_declaration.dart';
import '../ast/visitor.dart';
import '../context.dart';
import '../parser/_core/utils.dart';
import '../result.dart';
import '_core/dependencies.dart';
import '_core/unique_namer.dart';
import 'transformers/transform_compound.dart';
import 'transformers/transform_enum.dart';
import 'transformers/transform_extension.dart';
import 'transformers/transform_globals.dart';

class TransformationState {
  // Map from untransformed decleration to its transformed declaration, or null
  // if there is generated code for the declaration.
  final map = <Declaration, Declaration?>{};

  // All the bindings to be generated.
  final bindings = <Declaration>{};

  // Bindings that will be generated as stubs.
  final stubs = <Declaration>{};

  UniqueNamer globalNamer = UniqueNamer();

  // Names of all non-built-in top-level Swift declarations in the input.
  final originalTopLevelNames = <String>{};

  // Map from tuple signature to generated wrapper class
  final tupleWrappers = <String, ClassDeclaration>{};

  // Desired Dart name for generated wrapper classes (defaults to class.name).
  final wrapperDartNames = <ClassDeclaration, String>{};

  // Per-wrapper ObjC selector -> desired Dart member name overrides.
  final memberRenames = <ClassDeclaration, Map<String, String>>{};

  // Shared member namers for extensions targeting the same wrapper class.
  final extensionNamers = <ClassDeclaration, UniqueNamer>{};

  void recordMemberRename(
    ClassDeclaration owner,
    String objcSelector,
    String dartName,
  ) {
    memberRenames.putIfAbsent(owner, () => {})[objcSelector] = dartName;
  }
}

/// Transforms the given declarations into the desired ObjC wrapped
/// declarations, along with metadata about the generated wrappers.
(List<Declaration>, Swift2ObjCResult) transform(
  Context context,
  List<Declaration> declarations,
) {
  final state = TransformationState();
  state.originalTopLevelNames.addAll({
    for (final d in declarations)
      if (!d.isBuiltIn) d.name,
  });

  final includes = visit(
    context,
    FindIncludesVisitation(),
    declarations,
  ).includes;
  final directTransitives = visit(
    context,
    FindDirectTransitiveDepsVisitation(includes),
    includes,
  ).directTransitives;
  state.bindings.addAll(includes.union(directTransitives));
  final listDecls = visit(
    context,
    ListDeclsVisitation(includes, directTransitives),
    state.bindings,
  );
  final topLevelDecls = listDecls.topLevelDecls.toList();
  final extensionDecls = listDecls.extensionDecls.toList();
  state.stubs.addAll(listDecls.stubDecls);
  state.bindings.addAll(listDecls.stubDecls);

  state.globalNamer = UniqueNamer({
    ...state.originalTopLevelNames,
    ...state.bindings.map((declaration) => declaration.name),
  });

  final globals = Globals(
    functions: topLevelDecls.removeWhereType<GlobalFunctionDeclaration>(),
    variables: topLevelDecls.removeWhereType<GlobalVariableDeclaration>(),
  );

  final transformedDeclarations = [
    ...topLevelDecls.map(
      (d) => maybeTransformDeclaration(d, state.globalNamer, state),
    ),
    transformGlobals(globals, state.globalNamer, state),
  ].nonNulls.toList();

  // Transform extensions after compounds so state.map is populated with
  // the transformed wrapper classes that extensions need to reference.
  final transformedExtensions = extensionDecls
      .map((e) => transformExtension(e, state.globalNamer, state))
      .nonNulls
      .toList();

  final allClassDeclarations = [
    ...transformedDeclarations,
    ..._getPrimitiveWrapperClasses(state),
    ...state.tupleWrappers.values,
  ].sortedById();
  final sortedExtensions = transformedExtensions.sortedById();

  final result = _buildResult(allClassDeclarations, sortedExtensions, state);
  return ([...allClassDeclarations, ...sortedExtensions], result);
}

Swift2ObjCResult _buildResult(
  List<Declaration> declarations,
  List<ExtensionDeclaration> extensions,
  TransformationState state,
) {
  final classes = <GeneratedWrapperClass>[];

  void collectClasses(Declaration decl) {
    if (decl is ClassDeclaration && decl.hasObjCAnnotation) {
      classes.add(
        GeneratedWrapperClass(
          objCName: decl.name,
          dartName: state.wrapperDartNames[decl] ?? decl.name,
          isStub: decl.isStub,
          memberRenames: Map.unmodifiable(
            state.memberRenames[decl] ?? const {},
          ),
        ),
      );
      for (final nested in decl.nestedDeclarations) {
        collectClasses(nested);
      }
    }
  }

  for (final decl in declarations) {
    collectClasses(decl);
  }

  final extensionTargetObjCNames = {
    for (final ext in extensions) ext.extendedType.declaration.name,
  };

  return Swift2ObjCResult(
    classes: List.unmodifiable(classes),
    extensionTargetObjCNames: Set.unmodifiable(extensionTargetObjCNames),
  );
}

Declaration transformDeclaration(
  Declaration declaration,
  UniqueNamer parentNamer,
  TransformationState state, {
  bool nested = false,
}) =>
    maybeTransformDeclaration(
      declaration,
      parentNamer,
      state,
      nested: nested,
    ) ??
    declaration;

Declaration? maybeTransformDeclaration(
  Declaration declaration,
  UniqueNamer parentNamer,
  TransformationState state, {
  bool nested = false,
}) {
  if (!state.bindings.contains(declaration)) {
    return null;
  }

  if (state.map.containsKey(declaration)) {
    return state.map[declaration];
  }

  if (declaration is InnerNestableDeclaration &&
      declaration.nestingParent != null &&
      !nested) {
    // It's important that nested declarations are only transformed in the
    // context of their parent, so that their parentNamer is correct. So find
    // the top level declaration this is nested in, and transform that first.
    maybeTransformDeclaration(
      _topLevelNestingParent(declaration),
      state.globalNamer,
      state,
    );

    // Now that the parents are transformed, this declaration should have been
    // transformed, and will be in the cache.
    // TODO(https://github.com/dart-lang/native/issues/1358): This is brittle. Switch naming to a transformer.
    return state.map[declaration] ??
        maybeTransformDeclaration(
          declaration,
          parentNamer,
          state,
          nested: true,
        );
  }

  return switch (declaration) {
    ClassDeclaration() || StructDeclaration() => transformCompound(
      declaration as CompoundDeclaration,
      parentNamer,
      state,
    ),
    EnumDeclaration() => transformEnum(declaration, parentNamer, state),
    ExtensionDeclaration() => null,
    TypealiasDeclaration() => null,
    _ => throw UnimplementedError(),
  };
}

List<Declaration> _getPrimitiveWrapperClasses(TransformationState state) =>
    state.map.entries
        .where((entry) => entry.key is BuiltInDeclaration)
        .map((entry) => entry.value)
        .nonNulls
        .toList();

Declaration _topLevelNestingParent(Declaration declaration) =>
    declaration is InnerNestableDeclaration && declaration.nestingParent != null
    ? _topLevelNestingParent(declaration.nestingParent!)
    : declaration;
