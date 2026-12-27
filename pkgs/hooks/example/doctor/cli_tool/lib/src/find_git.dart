// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:convert';
import 'dart:io';

/// Resolves `git` on `PATH`.
Future<Uri?> findGit() async {
  try {
    final which = Platform.isWindows ? 'where.exe' : 'which';
    final result = await Process.run(which, ['git']);
    if (result.exitCode != 0) {
      return null;
    }
    final lines = LineSplitter.split(
      result.stdout as String,
    ).map((line) => line.trim()).where((line) => line.isNotEmpty).toList();
    if (lines.isEmpty) {
      return null;
    }
    return File(lines.first).uri;
  } on ProcessException {
    return null;
  }
}
