// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';

import 'package:ffigen/ffigen.dart';
import 'package:test/test.dart';

import '../test_utils.dart';

void main() {
  test('Objective-C on a non-macOS host throws UnsupportedError', () async {
    final generator = FfiGenerator(
      output: Output(dart: DartOutput(path: Uri.file('unused.dart'))),
      input: Input(
        entryPoints: [Uri.file(absPath('test/unit_tests/non_macos_host.h'))],
      ),
      objectiveC: const ObjectiveC(),
      visitors: const [],
    );
    final throwsUnsupported = throwsA(
      isA<UnsupportedError>().having(
        (e) => e.message,
        'message',
        contains('can only be generated on macOS'),
      ),
    );

    await expectLater(generator.generate(), throwsUnsupported);
    await expectLater(generator.dumpApi(), throwsUnsupported);
  }, skip: Platform.isMacOS);
}
