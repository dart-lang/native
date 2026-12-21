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

// Members (struct fields, C++ class methods, etc) can share a name with a
// top-level function or global, but must still avoid shadowing type names.
// https://github.com/dart-lang/native/issues/2850
void main() {
  group('member_toplevel_func_collision_test', () {
    group('struct', () {
      test('DynamicLibraryBindings', () async {
        await _expectBindings(
          header: 'struct_member_toplevel_func_collision.h',
          style: const DynamicLibraryBindings(wrapperName: 'Bindings'),
          expected:
              '_expected_struct_member_toplevel_func_collision_bindings.dart',
        );
      });

      test('NativeExternalBindings', () async {
        // Here the functions and globals are top-level Dart declarations,
        // rather than members of a wrapper class.
        await _expectBindings(
          header: 'struct_member_toplevel_func_collision.h',
          style: const NativeExternalBindings(assetId: 'test'),
          expected:
              '_expected_struct_member_toplevel_func_collision_'
              'native_bindings.dart',
        );
      });
    });

    test('C++ class', () async {
      await _expectBindings(
        header: 'cpp_class_member_toplevel_func_collision.h',
        style: const NativeExternalBindings(assetId: 'test'),
        expected:
            '_expected_cpp_class_member_toplevel_func_collision_bindings.dart',
        cpp: true,
      );
    });
  });
}

Future<void> _expectBindings({
  required String header,
  required BindingStyle style,
  required String expected,
  bool cpp = false,
}) async {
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
          cppClass: (node) => node.isIncluded = cpp,
        ),
      ],
      input: Input(
        entryPoints: [
          Uri.file(
            path.join(packagePathForTests, 'test', 'collision_tests', header),
          ),
        ],
        compilerOptions: [
          // Work around the windows-2025-vs2026 runner having VS 2026 MSVC STL
          // headers with an older preinstalled LLVM.
          if (cpp && Platform.isWindows)
            '-D_ALLOW_COMPILER_AND_STL_VERSION_MISMATCH',
        ],
        appendCompilerOptions: true,
      ),
      cpp: cpp ? const Cpp() : null,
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
