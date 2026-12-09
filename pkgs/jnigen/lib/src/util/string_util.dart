// Copyright (c) 2023, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

extension StringUtil on String {
  /// Makes the first letter uppercase.
  String capitalize() {
    return '${this[0].toUpperCase()}${substring(1)}';
  }

  /// Reverses an ASCII string.
  String get reversed => split('').reversed.join();
}

/// Splits a command line into arguments.
///
/// Arguments are separated by runs of spaces and tabs. A double quote (`"`)
/// toggles quoting and is not included in the returned arguments; inside
/// quotes, whitespace does not separate arguments. Quotes may appear
/// anywhere in an argument. There is no escape character, so a `"` always
/// toggles quoting — a `"` inside a quoted section ends it. An unterminated
/// quote causes the remainder of the command to be treated as a single
/// quoted argument.
List<String> splitCommandLine(String command) {
  final args = <String>[];
  final buffer = StringBuffer();
  var inQuotes = false;
  var tokenStarted = false;

  void flush() {
    if (tokenStarted) {
      args.add(buffer.toString());
      buffer.clear();
      tokenStarted = false;
    }
  }

  for (var i = 0; i < command.length; i++) {
    final char = command[i];
    if (char == '"') {
      inQuotes = !inQuotes;
      tokenStarted = true;
    } else if ((char == ' ' || char == '\t') && !inQuotes) {
      flush();
    } else {
      buffer.write(char);
      tokenStarted = true;
    }
  }
  flush();
  return args;
}
