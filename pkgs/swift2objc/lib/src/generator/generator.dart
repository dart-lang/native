// Copyright (c) 2024, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import '../ast/ast.dart';
import 'generate_class.dart';
import 'generate_extension.dart';

String generate(
  List<Declaration> declarations, {
  List<String> importedModuleNames = const [],
  String? preamble,
}) => [
  preamble,
  '',
  for (final moduleName in importedModuleNames) 'import $moduleName',
  '',
  ...declarations.map((decl) => generateDeclaration(decl).join('\n')),
  '',
].nonNulls.join('\n');

List<String> generateDeclaration(Declaration declaration) {
  return switch (declaration) {
    ClassDeclaration() => generateClass(declaration),
    ExtensionDeclaration() => generateExtension(declaration),
    _ => throw UnimplementedError(
      "$declaration generation isn't implemented yet",
    ),
  };
}
