// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'package:swift2objc/src/ast/ast.dart';
import 'package:swift2objc/src/config.dart';

ClassDeclaration makeClass(
  String name, {
  InputConfig? source,
  List<PropertyDeclaration> properties = const [],
  List<MethodDeclaration> methods = const [],
  List<InitializerDeclaration> initializers = const [],
  List<InnerNestableDeclaration> nestedDeclarations = const [],
  bool isIncluded = false,
  bool includeExtensions = true,
}) => ClassDeclaration(
  id: 'c:$name',
  name: name,
  source: source,
  availability: const [],
  properties: properties,
  methods: methods,
  initializers: initializers,
  nestedDeclarations: nestedDeclarations,
  isIncluded: isIncluded,
  includeExtensions: includeExtensions,
);

StructDeclaration makeStruct(
  String name, {
  InputConfig? source,
  List<PropertyDeclaration> properties = const [],
  List<MethodDeclaration> methods = const [],
  List<InitializerDeclaration> initializers = const [],
  List<InnerNestableDeclaration> nestedDeclarations = const [],
  bool isIncluded = false,
  bool includeExtensions = true,
}) => StructDeclaration(
  id: 's:$name',
  name: name,
  source: source,
  availability: const [],
  properties: properties,
  methods: methods,
  initializers: initializers,
  nestedDeclarations: nestedDeclarations,
  isIncluded: isIncluded,
  includeExtensions: includeExtensions,
);

EnumDeclaration makeEnum(
  String name, {
  InputConfig? source,
  List<EnumCaseDeclaration> cases = const [],
  List<PropertyDeclaration> properties = const [],
  List<MethodDeclaration> methods = const [],
  List<InitializerDeclaration> initializers = const [],
  List<InnerNestableDeclaration> nestedDeclarations = const [],
  bool isIncluded = false,
  bool includeExtensions = true,
}) => EnumDeclaration(
  id: 'e:$name',
  name: name,
  source: source,
  availability: const [],
  cases: cases,
  hasCases: cases.isNotEmpty,
  properties: properties,
  methods: methods,
  initializers: initializers,
  nestedDeclarations: nestedDeclarations,
  isIncluded: isIncluded,
  includeExtensions: includeExtensions,
);

ProtocolDeclaration makeProtocol(
  String name, {
  InputConfig? source,
  List<PropertyDeclaration> properties = const [],
  List<MethodDeclaration> methods = const [],
  List<InitializerDeclaration> initializers = const [],
  List<InnerNestableDeclaration> nestedDeclarations = const [],
  bool isIncluded = false,
  bool includeExtensions = true,
}) => ProtocolDeclaration(
  id: 'p:$name',
  name: name,
  source: source,
  availability: const [],
  properties: properties,
  methods: methods,
  initializers: initializers,
  conformedProtocols: const [],
  typeParams: const [],
  nestedDeclarations: nestedDeclarations,
  isIncluded: isIncluded,
  includeExtensions: includeExtensions,
);

EnumCaseDeclaration makeEnumCase(
  String id,
  String name, {
  List<EnumCaseParam> params = const [],
  bool isIncluded = true,
}) => EnumCaseDeclaration(
  id: id,
  name: name,
  source: null,
  availability: const [],
  params: params,
  isIncluded: isIncluded,
);

PropertyDeclaration makeProp(
  String id,
  String name,
  ReferredType type, {
  bool hasSetter = false,
  bool hasExplicitGetter = true,
  bool isStatic = false,
  bool isExtensionMember = false,
  bool isIncluded = true,
}) => PropertyDeclaration(
  id: id,
  name: name,
  source: null,
  availability: const [],
  type: type,
  hasSetter: hasSetter,
  hasExplicitGetter: hasExplicitGetter,
  isStatic: isStatic,
  isExtensionMember: isExtensionMember,
  isIncluded: isIncluded,
);

MethodDeclaration makeMethod(
  String id,
  String name,
  ReferredType returnType, {
  List<Parameter> params = const [],
  bool isStatic = false,
  bool isOperator = false,
  bool isExtensionMember = false,
  bool isIncluded = true,
}) => MethodDeclaration(
  id: id,
  name: name,
  source: null,
  availability: const [],
  returnType: returnType,
  params: params,
  isStatic: isStatic,
  isOperator: isOperator,
  isExtensionMember: isExtensionMember,
  isIncluded: isIncluded,
);

InitializerDeclaration makeInit(
  String id, {
  List<Parameter> params = const [],
  bool isExtensionMember = false,
  bool isIncluded = true,
}) => InitializerDeclaration(
  id: id,
  source: null,
  availability: const [],
  params: params,
  hasObjCAnnotation: false,
  isOverriding: false,
  throws: false,
  async: false,
  isFailable: false,
  isExtensionMember: isExtensionMember,
  isIncluded: isIncluded,
);

ExtensionDeclaration makeExtension(
  Declaration target, {
  InputConfig? source,
  List<PropertyDeclaration> properties = const [],
  List<MethodDeclaration> methods = const [],
  List<InitializerDeclaration> initializers = const [],
  bool isIncluded = false,
}) => ExtensionDeclaration(
  id: '${target.id}:ext',
  name: target.name,
  source: source,
  availability: const [],
  extendedType: target.asDeclaredType,
  properties: properties,
  methods: methods,
  initializers: initializers,
  isIncluded: isIncluded,
);

GlobalFunctionDeclaration makeGlobalFunc(
  String name, {
  InputConfig? source,
  ReferredType? returnType,
  bool isIncluded = false,
}) => GlobalFunctionDeclaration(
  id: 'gf:$name',
  name: name,
  source: source,
  availability: const [],
  params: const [],
  returnType: returnType ?? intType,
  isIncluded: isIncluded,
);

GlobalVariableDeclaration makeGlobalVar(
  String name, {
  InputConfig? source,
  ReferredType? type,
  bool isIncluded = false,
}) => GlobalVariableDeclaration(
  id: 'gv:$name',
  name: name,
  source: source,
  availability: const [],
  type: type ?? intType,
  isConstant: true,
  throws: false,
  async: false,
  isIncluded: isIncluded,
);
