// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'package:record_use/record_use.dart';
import 'package:test/test.dart';

import '../test_data.dart';

void main() {
  group('Recordings.fromJson validation', () {
    test('Recordings.fromJson fails for invalid JSON', () {
      final json = recordedUses.toJson();
      // Modify the first definition's URI to be an invalid type.
      final definitions = json['definitions'] as List;
      final definition = definitions[0] as Map;
      definition['uri'] = 123; // Should be a string

      expect(
        () => Recordings.fromJson(json),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('Validation errors for record use file:'),
          ),
        ),
      );
    });

    test('Recordings.fromJson fails for empty static_calls uses', () {
      final json = recordedUses.toJson();
      final uses = json['uses'] as Map;
      final staticCalls = uses['static_calls'] as List;
      (staticCalls[0] as Map)['uses'] = <Object?>[];

      expect(
        () => Recordings.fromJson(json),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            allOf(
              contains('Validation errors for record use file:'),
              contains('uses.static_calls.0.uses'),
            ),
          ),
        ),
      );
    });

    test('Recordings.fromJson fails for empty instances uses', () {
      final json = recordedUses.toJson();
      final uses = json['uses'] as Map;
      final instances = uses['instances'] as List;
      (instances[0] as Map)['uses'] = <Object?>[];

      expect(
        () => Recordings.fromJson(json),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            allOf(
              contains('Validation errors for record use file:'),
              contains('uses.instances.0.uses'),
            ),
          ),
        ),
      );
    });

    test('Recordings.fromJson fails for empty definition path', () {
      final json = recordedUses.toJson();
      final definitions = json['definitions'] as List;
      (definitions[0] as Map)['path'] = <Object?>[];

      expect(
        () => Recordings.fromJson(json),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            allOf(
              contains('Validation errors for record use file:'),
              contains('definitions.0.path'),
            ),
          ),
        ),
      );
    });
  });
}
