// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';

import 'package:ffigen/ffigen.dart';
import 'package:test/test.dart';

import '../test_utils.dart';

void main() {
  final header = Uri.file(absPath('test/unit_tests/non_macos_host.h'));

  test('Objective-C on a non-macOS host throws UnsupportedError', () async {
    final generator = FfiGenerator(
      output: Output(dart: DartOutput(path: Uri.file('unused.dart'))),
      input: Input(entryPoints: [header]),
      objectiveC: const ObjectiveC(),
    );

    await expectLater(
      generator.generate(),
      throwsA(
        isA<UnsupportedError>().having(
          (e) => e.message,
          'message',
          contains('can only be generated on macOS'),
        ),
      ),
    );
  }, skip: Platform.isMacOS);

  test('C bindings still generate on any host', () async {
    final tempDir = Directory.systemTemp.createTempSync('ffigen_host_test');
    addTearDown(() => tempDir.deleteSync(recursive: true));
    final output = File('${tempDir.path}/bindings.dart');

    await FfiGenerator(
      output: Output(dart: DartOutput(path: output.uri)),
      input: Input(entryPoints: [header]),
      visitors: [Visitor(func: (node) => node.isIncluded = true)],
    ).generate(logger: createTestLogger());

    expect(output.readAsStringSync(), contains('int add('));
  });
}
