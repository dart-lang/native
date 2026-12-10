// Copyright (c) 2024, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import '../../ast/_core/interfaces/compound_declaration.dart';
import '../../ast/_core/shared/name_utils.dart';
import '../../ast/declarations/compounds/enum_declaration.dart';

class UniqueNamer {
  final Set<String> _usedNames;

  UniqueNamer([Iterable<String> usedNames = const <String>[]])
    : _usedNames = usedNames.toSet();

  UniqueNamer.inCompound(CompoundDeclaration compoundDeclaration)
    : _usedNames = {
        ...compoundDeclaration.methods.map((method) => method.name),
        ...compoundDeclaration.properties.map((property) => property.name),
        if (compoundDeclaration is EnumDeclaration)
          ...compoundDeclaration.cases.map((c) => c.name),
        ...compoundDeclaration.nestedDeclarations.map((d) => d.name),
      };

  bool isUsed(String name) => _usedNames.contains(sanitizeIdentifier(name));

  String makeUnique(String name) {
    final uniqueName = sanitizeIdentifier(name);

    if (!_usedNames.contains(uniqueName)) {
      _usedNames.add(uniqueName);
      return uniqueName;
    }

    var counter = 0;
    var candidateName = uniqueName;

    do {
      counter++;
      candidateName = '$uniqueName$counter';
    } while (_usedNames.contains(candidateName));

    _usedNames.add(candidateName);
    return candidateName;
  }
}
