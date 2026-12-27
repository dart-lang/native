// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:convert';
import 'dart:io';

import 'package:code_assets/code_assets.dart';

final _linuxPaths = {
  Architecture.arm64: <String>[],
  Architecture.x64: ['/usr/lib/x86_64-linux-gnu/libsqlite3.so'],
};

/// Resolves `libsqlite3.so` in default system locations on Linux.
Uri? findLinuxLibsqlite3() {
  final knownPaths = _linuxPaths[Architecture.current] ?? const [];
  for (final knownPath in knownPaths) {
    final file = File(knownPath);
    if (file.existsSync()) {
      return File(file.resolveSymbolicLinksSync()).uri;
    }
  }
  return null;
}

/// Resolves `brew` on `PATH` on macOS.
Uri? findBrew() {
  final ProcessResult result;
  try {
    result = Process.runSync('which', ['brew']);
  } on ProcessException {
    return null;
  }
  if (result.exitCode != 0) {
    return null;
  }
  final lines = LineSplitter.split(
    result.stdout as String,
  ).map((line) => line.trim()).where((line) => line.isNotEmpty);
  if (lines.isEmpty) {
    return null;
  }
  return File(lines.first).uri;
}

/// Resolves `libsqlite3.dylib` via Homebrew on macOS.
Uri? findMacOSLibsqlite3({Uri? brew}) {
  final brewUri = brew ?? findBrew();
  if (brewUri == null) {
    return null;
  }
  final ProcessResult brewPrefixResult;
  try {
    brewPrefixResult = Process.runSync(brewUri.toFilePath(), [
      '--prefix',
      'sqlite',
    ]);
  } on ProcessException {
    return null;
  }
  if (brewPrefixResult.exitCode != 0) {
    return null;
  }
  final prefix = (brewPrefixResult.stdout as String).trim();
  if (prefix.isEmpty || !Directory(prefix).existsSync()) {
    return null;
  }
  final sqliteDir = Uri.directory(Directory(prefix).resolveSymbolicLinksSync());
  final libsqliteFile = File.fromUri(sqliteDir.resolve('lib/libsqlite3.dylib'));
  if (!libsqliteFile.existsSync()) {
    return null;
  }
  return Uri.file(libsqliteFile.resolveSymbolicLinksSync());
}
