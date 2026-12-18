// Copyright (c) 2024, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'declaration.dart';
import 'initializer_declaration.dart';
import 'method_declaration.dart';
import 'nestable_declaration.dart';
import 'property_declaration.dart';
import 'protocol_conformable.dart';
import 'subscript_declaration.dart';
import 'type_parameterizable.dart';

/// An interface for the declaration of all compound Swift entities.
/// See `ClassDeclaration`, `StructDeclaration` and `ProtocolDeclaration`
/// for concrete implementations.
abstract interface class CompoundDeclaration
    implements
        Declaration,
        TypeParameterizable,
        ProtocolConformable,
        OuterNestableDeclaration,
        InnerNestableDeclaration {
  abstract List<PropertyDeclaration> properties;
  abstract List<MethodDeclaration> methods;
  abstract List<SubscriptDeclaration> subscripts;
  abstract List<InitializerDeclaration> initializers;
  abstract bool isIncluded;
  abstract bool includeExtensions;
}
