// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

const _operatorNames = <String, String>{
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

final _nonWordRegex = RegExp(r'\W');

/// Sanitizes [name] into a valid identifier, mapping known Swift operators to
/// descriptive names and unknown non-word strings to `'operatorOverload'`.
String sanitizeIdentifier(String name) {
  if (name.isEmpty) return 'unnamed';
  final mapped = _operatorNames[name];
  if (mapped != null) return mapped;
  return _nonWordRegex.hasMatch(name) ? 'operatorOverload' : name;
}
