// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import '../../ast/_core/shared/parameter.dart';

/// Prepositions from Swift's `lib/Basic/PartsOfSpeech.def` (`PREPOSITION`).
/// `swiftc` omits the implicit `With` connector when forming an Objective-C
/// selector if the first argument label starts with one of these words, or if
/// the method base name ends with one of these words.
const _objcPrepositions = <String>{
  'above',
  'after',
  'along',
  'alongside',
  'as',
  'at',
  'before',
  'below',
  'by',
  'following',
  'for',
  'from',
  'given',
  'in',
  'including',
  'inside',
  'into',
  'matching',
  'of',
  'on',
  'passing',
  'preceding',
  'since',
  'to',
  'until',
  'using',
  'via',
  'when',
  'with',
  'within',
};

/// Computes the Objective-C selector that `swiftc` generates for an `@objc`
/// Swift method or initializer with [baseName], transformed [params], [throws],
/// and [async].
String computeObjCMethodSelector({
  required String baseName,
  required List<Parameter> params,
  required bool throws,
  required bool async,
}) {
  if (params.isEmpty) {
    if (async) return '${baseName}WithCompletionHandler:';
    if (throws) return '${baseName}AndReturnError:';
    return baseName;
  }

  final labels = [
    for (final p in params) p.name == '_' ? '' : p.name,
    if (async) 'completionHandler' else if (throws) 'error',
  ];

  final buf = StringBuffer(baseName);
  final first = labels.first;
  if (first.isNotEmpty) {
    final omitWith =
        _isPreposition(_getFirstWord(first)) ||
        _isPreposition(_getLastWord(baseName));
    if (omitWith) {
      buf.write(_capitalizeFirst(first));
    } else {
      buf.write('With${_capitalizeFirst(first)}');
    }
  }
  buf.write(':');
  for (final label in labels.skip(1)) {
    buf.write('$label:');
  }
  return buf.toString();
}

String _capitalizeFirst(String s) =>
    s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

bool _isPreposition(String word) =>
    _objcPrepositions.contains(word.toLowerCase());

bool _isUpper(String s, int index) {
  final c = s.codeUnitAt(index);
  return c >= 0x41 && c <= 0x5A;
}

bool _isLower(String s, int index) {
  final c = s.codeUnitAt(index);
  return c >= 0x61 && c <= 0x7A;
}

bool _isPluralSuffix(String word) =>
    word == 's' || word == 'es' || word == 'ies';

/// Mirrors Swift's `camel_case::getFirstWord` (`lib/Basic/StringExtras.cpp`).
String _getFirstWord(String s) {
  if (s.isEmpty) return '';
  if (s[0] == '_') return '_';

  final n = s.length;
  var i = 0;
  while (i < n && _isUpper(s, i)) {
    i++;
  }

  if (i > 1) {
    var endOfNext = i;
    while (endOfNext < n && _isLower(s, endOfNext)) {
      endOfNext++;
    }
    if (i == n ||
        (_isPluralSuffix(s.substring(i, endOfNext)) &&
            s.substring(i - 1, endOfNext) != 'Is')) {
      return s.substring(0, endOfNext);
    }
    if (_isLower(s, i)) return s.substring(0, i - 1);
    return s.substring(0, i);
  }

  while (i < n && !_isUpper(s, i) && s[i] != '_') {
    i++;
  }
  return s.substring(0, i);
}

/// Mirrors Swift's `camel_case::getLastWord` (`lib/Basic/StringExtras.cpp`).
String _getLastWord(String s) {
  if (s.isEmpty) return '';

  final n = s.length;
  var i = n;
  while (i > 0 && !_isUpper(s, i - 1) && s[i - 1] != '_') {
    i--;
  }

  var effectiveEnd = n;
  if (i > 0 && _isPluralSuffix(s.substring(i, n))) {
    effectiveEnd = i;
    while (i > 0 && !_isUpper(s, i - 1) && s[i - 1] != '_') {
      i--;
    }
  }

  if (i < effectiveEnd) {
    if (i != 0 && _isLower(s, i) && s[i - 1] != '_') {
      i--;
    }
    return s.substring(i, n);
  }

  if (s[i - 1] == '_') return '_';

  while (i > 0 && _isUpper(s, i - 1)) {
    i--;
  }
  return s.substring(i, n);
}
