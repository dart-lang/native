// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'package:ffigen/ffigen.dart';
import 'package:ffigen/src/header_parser.dart' show parse;
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../test_utils.dart';

void main() {
  group('record_use_test', () {
    test('Expected Bindings', () async {
      final headerFile = absPath(
        p.join('test', 'header_parser_tests', 'record_use.h'),
      );
      final generator = FfiGenerator(
        input: Input(entryPoints: [Uri.file(headerFile)]),
        visitors: [
          Visitor(
            func: (node) {
              node.isIncluded = true;
              node.recordUse = true;
              if (node.name == 'sum') {
                node.name = 'add';
              }
            },
          ),
        ],
        output: Output(
          dart: DartOutput(path: Uri.file('unused.dart')),
          style: const NativeExternalBindings(),
          recordUseMapping: Uri.file('unused_mapping.dart'),
        ),
      );

      final context = testContext(generator);
      final library = parse(context);

      await matchLibraryWithExpected(
        context,
        library,
        'record_use_bindings.dart',
        [
          'test',
          'header_parser_tests',
          'expected_bindings',
          '_expected_record_use_bindings.g.dart',
        ],
      );

      await matchRecordUseMappingWithExpected(
        context,
        library,
        'record_use_mapping.dart',
        [
          'test',
          'header_parser_tests',
          'expected_bindings',
          '_expected_record_use_mapping.g.dart',
        ],
      );
    });
  });
}
