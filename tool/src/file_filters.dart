// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';

/// Whether [filePath] is in a directory that tools should skip.
bool isIgnored(String filePath) {
  final segments = filePath.split(RegExp(r'[/\\]'));
  for (var i = 0; i < segments.length; i++) {
    final segment = segments[i];
    if (segment == '.dart_tool' || segment == '.git' || segment == '.jj') {
      return true;
    }
    if (segment == 'build') {
      // Only ignore 'build' if it's a sibling of 'pubspec.yaml'.
      final parentPath = segments.take(i).join(Platform.pathSeparator);
      final pubspec = File(
        parentPath.isEmpty
            ? 'pubspec.yaml'
            : '$parentPath${Platform.pathSeparator}pubspec.yaml',
      );
      if (pubspec.existsSync()) {
        return true;
      }
    }
  }
  return false;
}

/// Whether a file looks generated, based on its header comment and name.
bool fileIsGenerated(String fileContents, String filePath) =>
    filePath.endsWith('.g.dart') ||
    fileContents
        .split('\n')
        .map((line) => line.trim())
        .takeWhile((line) => line.startsWith('//') || line.isEmpty)
        .any((line) => line.toLowerCase().contains('generate'));
