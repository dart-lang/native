// Copyright (c) 2025, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:convert';

import 'package:swift2objc/src/parser/_core/json.dart';
import 'package:swift2objc/src/parser/_core/utils.dart';
import 'package:test/test.dart';

void main() {
  group('parseAvailability', () {
    test('parses wildcard unavailable entry without a domain', () {
      final symbolJson = Json(
        jsonDecode('''
          {
            "availability": [
              { "isUnconditionallyUnavailable": true }
            ]
          }
        '''),
      );

      final availability = parseAvailability(symbolJson);

      expect(availability, hasLength(1));
      expect(availability.single.domain, '*');
      expect(availability.single.unavailable, isTrue);
      expect(availability.single.introduced, isNull);
      expect(availability.single.deprecated, isNull);
      expect(availability.single.obsoleted, isNull);
    });

    test('parses wildcard deprecated entry without a domain', () {
      final symbolJson = Json(
        jsonDecode('''
          {
            "availability": [
              {
                "deprecated": { "major": 1, "minor": 0, "patch": 0 }
              }
            ]
          }
        '''),
      );

      final availability = parseAvailability(symbolJson);

      expect(availability, hasLength(1));
      expect(availability.single.domain, '*');
      expect(availability.single.unavailable, isFalse);
      expect(availability.single.deprecated?.major, 1);
    });

    test('preserves platform-specific availability entries', () {
      final symbolJson = Json(
        jsonDecode('''
          {
            "availability": [
              {
                "domain": "iOS",
                "introduced": { "major": 13, "minor": 0, "patch": 0 },
                "deprecated": { "major": 17, "minor": 0, "patch": 0 }
              },
              {
                "domain": "macOS",
                "introduced": { "major": 10, "minor": 15, "patch": 0 }
              }
            ]
          }
        '''),
      );

      final availability = parseAvailability(symbolJson);

      expect(availability, hasLength(2));
      expect(availability[0].domain, 'iOS');
      expect(availability[0].introduced?.major, 13);
      expect(availability[0].deprecated?.major, 17);
      expect(availability[1].domain, 'macOS');
      expect(availability[1].introduced?.major, 10);
    });

    test('parses mixed wildcard and platform-specific entries', () {
      final symbolJson = Json(
        jsonDecode('''
          {
            "availability": [
              { "isUnconditionallyUnavailable": true },
              {
                "domain": "iOS",
                "introduced": { "major": 13, "minor": 0, "patch": 0 }
              }
            ]
          }
        '''),
      );

      final availability = parseAvailability(symbolJson);

      expect(availability, hasLength(2));
      expect(availability[0].domain, '*');
      expect(availability[0].unavailable, isTrue);
      expect(availability[1].domain, 'iOS');
      expect(availability[1].introduced?.major, 13);
    });

    test('returns empty list when availability is absent', () {
      final symbolJson = Json(jsonDecode('{}'));

      expect(parseAvailability(symbolJson), isEmpty);
    });
  });

  group('isObsoleted', () {
    test('wildcard unconditionally unavailable symbol is obsoleted', () {
      final symbolJson = Json(
        jsonDecode('''
          {
            "availability": [
              { "isUnconditionallyUnavailable": true }
            ]
          }
        '''),
      );

      expect(isObsoleted(symbolJson), isTrue);
    });

    test('wildcard obsoleted symbol is obsoleted', () {
      final symbolJson = Json(
        jsonDecode('''
          {
            "availability": [
              {
                "obsoleted": { "major": 2, "minor": 0, "patch": 0 }
              }
            ]
          }
        '''),
      );

      expect(isObsoleted(symbolJson), isTrue);
    });

    test('Swift-domain obsoleted symbol is obsoleted', () {
      final symbolJson = Json(
        jsonDecode('''
          {
            "availability": [
              {
                "domain": "Swift",
                "obsoleted": { "major": 5, "minor": 0, "patch": 0 }
              }
            ]
          }
        '''),
      );

      expect(isObsoleted(symbolJson), isTrue);
    });

    test('platform-specific unconditionally unavailable is not obsoleted', () {
      final symbolJson = Json(
        jsonDecode('''
          {
            "availability": [
              {
                "domain": "iOS",
                "isUnconditionallyUnavailable": true
              }
            ]
          }
        '''),
      );

      expect(isObsoleted(symbolJson), isFalse);
    });

    test('deprecated and introduced entries are not obsoleted', () {
      final symbolJson = Json(
        jsonDecode('''
          {
            "availability": [
              {
                "domain": "iOS",
                "introduced": { "major": 13, "minor": 0, "patch": 0 },
                "deprecated": { "major": 17, "minor": 0, "patch": 0 }
              },
              { "deprecated": { "major": 1, "minor": 0, "patch": 0 } }
            ]
          }
        '''),
      );

      expect(isObsoleted(symbolJson), isFalse);
    });

    test('absent availability is not obsoleted', () {
      expect(isObsoleted(Json(jsonDecode('{}'))), isFalse);
    });
  });
}
