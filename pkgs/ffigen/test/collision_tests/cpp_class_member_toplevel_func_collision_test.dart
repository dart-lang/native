// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';

import 'package:ffigen/src/config_provider.dart';
import 'package:ffigen/src/config_provider/public_ast.dart' as public_ast;
import 'package:ffigen/src/header_parser.dart' as parser;
import 'package:path/path.dart' as path;
import 'package:test/test.dart';

import '../test_utils.dart';

void main() {
  group('cpp_class_member_toplevel_func_collision_test', () {
    test('NativeExternalBindings', () async {
      const header = 'cpp_class_member_toplevel_func_collision.h';
      const expected =
          '_expected_cpp_class_member_toplevel_func_collision_bindings.dart';
      final context = testContext(
        FfiGenerator(
          output: Output(
            dart: DartOutput(path: Uri.file('unused')),
            style: const NativeExternalBindings(assetId: 'test'),
          ),
          visitors: [
            public_ast.Visitor(
              func: (node) => node.isIncluded = true,
              global: (node) => node.isIncluded = true,
              struct: (node) => node.isIncluded = true,
              cppClass: (node) => node.isIncluded = true,
            ),
          ],
          input: Input(
            entryPoints: [
              Uri.file(
                path.join(
                  packagePathForTests,
                  'test',
                  'collision_tests',
                  header,
                ),
              ),
            ],
            compilerOptions: [
              // Work around the windows-2025-vs2026 runner having VS 2026
              // MSVC STL headers with an older preinstalled LLVM.
              if (Platform.isWindows)
                '-D_ALLOW_COMPILER_AND_STL_VERSION_MISMATCH',
            ],
            appendCompilerOptions: true,
          ),
          cpp: const Cpp(),
        ),
      );
      final library = parser.parse(context);

      await matchLibraryWithExpected(
        context,
        library,
        '${expected}_output.dart',
        ['test', 'collision_tests', 'expected_bindings', expected],
      );
    });
  });
}
