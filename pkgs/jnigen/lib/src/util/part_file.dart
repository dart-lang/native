// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

/// Returns the URI of the internal part file for a generated Dart library.
///
/// Preserves the `.g.dart` suffix for generated files.
Uri partFileUri(Uri libraryUri) {
  final segments = libraryUri.pathSegments.toList();
  final fileName = segments.last;
  final suffix = fileName.endsWith('.g.dart') ? '.g.dart' : '.dart';

  segments[segments.length - 1] =
      '${fileName.substring(0, fileName.length - suffix.length)}'
      '.internal$suffix';

  return libraryUri.replace(pathSegments: segments);
}