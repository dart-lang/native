// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'package:jnigen/src/util/part_file.dart';
import 'package:test/test.dart';

void main() {
  group('partFileUri', () {
    test('ordinary Dart filename', () {
      expect(
        partFileUri(Uri.parse('file:///bindings/foo.dart')),
        Uri.parse('file:///bindings/foo.internal.dart'),
      );
    });

    test('preserves generated file suffix', () {
      expect(
        partFileUri(Uri.parse('file:///bindings/foo.g.dart')),
        Uri.parse('file:///bindings/foo.internal.g.dart'),
      );
    });

    test('preserves parent directory', () {
      expect(
        partFileUri(Uri.parse('file:///a/b/c/foo.dart')),
        Uri.parse('file:///a/b/c/foo.internal.dart'),
      );
    });

    test('preserves encoded filenames', () {
      expect(
        partFileUri(Uri.parse('file:///bindings/my%20file.dart')),
        Uri.parse('file:///bindings/my%20file.internal.dart'),
      );
    });

    test('supports relative URIs', () {
      expect(
        partFileUri(Uri.parse('foo.dart')),
        Uri.parse('foo.internal.dart'),
      );
    });
  });
}
