// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'package:swift2objc/src/ast/ast.dart';
import 'package:test/test.dart';

AvailabilityVersion _v(int major, [int? minor, int? patch]) =>
    AvailabilityVersion(major: major, minor: minor, patch: patch);

void main() {
  group('AvailabilityVersion.compareTo', () {
    test('compares major, minor, and patch versions', () {
      expect(_v(10).compareTo(_v(11)), lessThan(0));
      expect(_v(12, 1).compareTo(_v(12, 2)), lessThan(0));
      expect(_v(12, 1, 1).compareTo(_v(12, 1, 2)), lessThan(0));
      expect(_v(12, 2).compareTo(_v(12, 1, 9)), greaterThan(0));
    });

    test('treats omitted minor and patch as zero', () {
      expect(_v(12).compareTo(_v(12, 0)), 0);
      expect(_v(12).compareTo(_v(12, 0, 0)), 0);
      expect(_v(12, 1).compareTo(_v(12, 1, 0)), 0);
      expect(_v(12).compareTo(_v(12, 0, 1)), lessThan(0));
      expect(_v(12, 1).compareTo(_v(12, 0, 9)), greaterThan(0));
    });
  });
}
