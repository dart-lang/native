// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'package:swift2objc/src/ast/_core/interfaces/availability.dart';
import 'package:swift2objc/src/ast/_core/interfaces/declaration.dart';
import 'package:swift2objc/src/ast/ast_node.dart';
import 'package:swift2objc/src/config.dart';
import 'package:swift2objc/src/generator/_core/utils.dart';
import 'package:test/test.dart';

class _TestDeclaration extends AstNode implements Declaration {
  @override
  final String id = 'test';

  @override
  final String name = 'Test';

  @override
  final InputConfig? source = null;

  @override
  final int? lineNumber = null;

  @override
  final List<AvailabilityInfo> availability;

  _TestDeclaration(this.availability);
}

void main() {
  group('generateAvailability', () {
    test('returns empty list when declaration has no availability', () {
      expect(generateAvailability(_TestDeclaration([])), isEmpty);
    });

    test('sorts @available annotations deterministically', () {
      final macOs = AvailabilityInfo(
        domain: 'macOS',
        unavailable: false,
        introduced: AvailabilityVersion(major: 12, minor: 0, patch: null),
        deprecated: AvailabilityVersion(major: 14, minor: 0, patch: null),
        obsoleted: null,
      );
      final ios = AvailabilityInfo(
        domain: 'iOS',
        unavailable: false,
        introduced: AvailabilityVersion(major: 15, minor: 1, patch: 2),
        deprecated: null,
        obsoleted: null,
      );
      final wildcard = AvailabilityInfo(
        domain: '*',
        unavailable: true,
        introduced: null,
        deprecated: null,
        obsoleted: null,
      );

      const expected = [
        '@available(*, unavailable)',
        '@available(iOS, introduced: 15.1.2)',
        '@available(macOS, introduced: 12.0, deprecated: 14.0)',
      ];

      expect(
        generateAvailability(_TestDeclaration([macOs, ios, wildcard])),
        expected,
      );
      expect(
        generateAvailability(_TestDeclaration([ios, wildcard, macOs])),
        expected,
      );
      expect(
        generateAvailability(_TestDeclaration([wildcard, macOs, ios])),
        expected,
      );
    });
  });
}
