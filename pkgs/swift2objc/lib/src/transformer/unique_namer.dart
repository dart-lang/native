// Copyright (c) 2024, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import '../ast/ast.dart';

class UniqueNamer {
  final Set<String> _usedNames;
  final Map<String, String> operatorNames = {
    '+': 'add',
    '-': 'subtract',
    '*': 'multiply',
    '/': 'divide',
    '%': 'modulo',

    '==': 'equals',
    '!=': 'notEquals',
    '===': 'strictEquals',
    '!==': 'strictNotEquals',

    '<': 'lessThan',
    '<=': 'lessThanOrEquals',
    '>': 'greaterThan',
    '>=': 'greaterThanOrEquals',

    '!': 'not',
    '&&': 'logicalAnd',
    '||': 'logicalOr',

    '&': 'and',
    '|': 'or',
    '^': 'xor',
    '~': 'bitwiseNot',

    '<<': 'shiftLeft',
    '>>': 'shiftRight',

    '=': 'assign',
    '+=': 'addAssign',
    '-=': 'subtractAssign',
    '*=': 'multiplyAssign',
    '/=': 'divideAssign',
    '%=': 'moduloAssign',
    '&=': 'andAssign',
    '|=': 'orAssign',
    '^=': 'xorAssign',
    '<<=': 'shiftLeftAssign',
    '>>=': 'shiftRightAssign',

    '++': 'increment',
    '--': 'decrement',

    '??': 'nilCoalescing',
    '?': 'question',

    '...': 'closedRange',
    '..<': 'halfOpenRange',

    '.': 'dot',
  };

  UniqueNamer([Iterable<String> usedNames = const <String>[]])
    : _usedNames = usedNames.map(_normalizeName).toSet();

  UniqueNamer.inCompound(CompoundDeclaration compoundDeclaration)
    : _usedNames = {
        ...compoundDeclaration.methods.map(
          (method) => _normalizeName(method.name),
        ),
        ...compoundDeclaration.properties.map(
          (property) => _normalizeName(property.name),
        ),
        if (compoundDeclaration is EnumDeclaration)
          ...compoundDeclaration.cases.map(
            (enumCase) => _normalizeName(enumCase.name),
          ),
      };

  /// Marks [name] as used without sanitizing or renaming it.
  void reserve(String name) {
    _usedNames.add(_normalizeName(name));
  }

  String makeUnique(String name) {
    final uniqueName = _sanitize(name);

    if (!_usedNames.contains(_normalizeName(uniqueName))) {
      _usedNames.add(_normalizeName(uniqueName));
      return uniqueName;
    }

    var counter = 0;
    var candidateName = uniqueName;

    do {
      counter++;
      candidateName = _addSuffix(uniqueName, counter);
    } while (_usedNames.contains(_normalizeName(candidateName)));

    _usedNames.add(_normalizeName(candidateName));
    return candidateName;
  }

  String _sanitize(String name) {
    if (name.isEmpty) return 'unnamed';

    if (operatorNames.containsKey(name)) {
      return operatorNames[name]!;
    }

    if (_isBacktickEscaped(name)) return name;

    return RegExp(r'\W').hasMatch(name) ? 'operatorOverload' : name;
  }

  String _addSuffix(String name, int counter) {
    if (_isBacktickEscaped(name)) {
      final innerName = _stripBackticks(name);
      return '`$innerName$counter`';
    }
    return '$name$counter';
  }

  static bool _isBacktickEscaped(String name) =>
      name.length >= 3 &&
      name.startsWith('`') &&
      name.endsWith('`') &&
      !RegExp(r'\W').hasMatch(name.substring(1, name.length - 1));

  static String _stripBackticks(String name) =>
      name.length >= 2 && name.startsWith('`') && name.endsWith('`')
      ? name.substring(1, name.length - 1)
      : name;

  static String _normalizeName(String name) => _stripBackticks(name);
}
