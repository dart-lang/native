// Copyright (c) 2024, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import '../ast/ast.dart';
import 'generate_class.dart';
import 'utils.dart';

List<String> generateExtension(ExtensionDeclaration declaration) {
  return [
    ...generateAvailability(declaration, parent: null),
    '@objc extension ${declaration.extendedType.declaration.fullName} {',
    ...[
      for (final method in declaration.methods)
        ...generateClassMethod(method, parent: declaration),
      for (final property in declaration.properties)
        ...generateClassProperty(property, parent: declaration),
      for (final init in declaration.initializers)
        ...generateInitializer(
          init,
          isPublic: true,
          isConvenience: true,
          parent: declaration,
        ),
    ].indent(),
    '}\n',
  ];
}
