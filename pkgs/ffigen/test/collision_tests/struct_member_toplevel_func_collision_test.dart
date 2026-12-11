// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'package:ffigen/src/config_provider.dart';
import 'package:ffigen/src/config_provider/public_ast.dart' as public_ast;
import 'package:ffigen/src/header_parser.dart' as parser;
import 'package:path/path.dart' as path;
import 'package:test/test.dart';

import '../test_utils.dart';

void main() {
  group('struct_member_toplevel_func_collision_test', () {
    test('DynamicLibraryBindings', () async {
      await _expectBindings(
        style: const DynamicLibraryBindings(wrapperName: 'Bindings'),
        expected:
            '_expected_struct_member_toplevel_func_collision_bindings.dart',
      );
    });

    test('NativeExternalBindings', () async {
      // Here the functions and globals are top-level Dart declarations, rather
      // than members of a wrapper class.
      await _expectBindings(
        style: const NativeExternalBindings(assetId: 'test'),
        expected:
            '_expected_struct_member_toplevel_func_collision_'
            'native_bindings.dart',
      );
    });
  });
}

Future<void> _expectBindings({
  required BindingStyle style,
  required String expected,
}) async {
  const header = 'struct_member_toplevel_func_collision.h';
  final context = testContext(
    FfiGenerator(
      output: Output(
        dart: DartOutput(path: Uri.file('unused')),
        style: style,
      ),
      visitors: [
        public_ast.Visitor(
          func: (node) => node.isIncluded = true,
          global: (node) => node.isIncluded = true,
          struct: (node) => node.isIncluded = true,
          union: (node) => node.isIncluded = true,
        ),
      ],
      input: Input(
        entryPoints: [
          Uri.file(
            path.join(packagePathForTests, 'test', 'collision_tests', header),
          ),
        ],
      ),
    ),
  );
  final library = parser.parse(context);

  await matchLibraryWithExpected(context, library, '${expected}_output.dart', [
    'test',
    'collision_tests',
    'expected_bindings',
    expected,
  ]);
}
