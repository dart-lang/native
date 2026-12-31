// Copyright (c) 2020, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'package:cli_util/cli_util.dart';
import 'package:ffigen/ffigen.dart';
import 'package:ffigen/src/code_generator.dart';
import 'package:ffigen/src/header_parser.dart' as parser;
import 'package:ffigen/src/strings.dart' as strings;
import 'package:path/path.dart' as path;
import 'package:test/test.dart';

import '../test_utils.dart';

late Library actual;

void main() {
  group('dart_handle_test', () {
    setUpAll(() {
      actual = parser.parse(
        testContext(
          testConfig('''
${strings.name}: 'NativeLibrary'
${strings.description}: 'Dart_Handle Test'
${strings.output}: 'unused'
${strings.compilerOpts}: '-I${path.join(sdkPath!, "include")}'

${strings.headers}:
  ${strings.entryPoints}:
    - '${absPath('test/header_parser_tests/dart_handle.h')}'
  ${strings.includeDirectives}:
    - '**dart_handle.h'
        '''),
        ),
      );
    });
    test('Expected Bindings', () async {
      final context = testContext();
      await matchLibraryWithExpected(
        context,
        actual,
        'header_parser_dart_handle_test_output.dart',
        [
          'test',
          'header_parser_tests',
          'expected_bindings',
          '_expected_dart_handle_bindings.g.dart',
        ],
      );
    });
    test('Native external bindings use Object?', () {
      final headerUri = Uri.file(
        absPath('test/header_parser_tests/dart_handle.h'),
      );
      final nativeLibrary = parser.parse(
        testContext(
          FfiGenerator(
            output: Output(
              dart: DartOutput(path: Uri.file('unused')),
              style: const NativeExternalBindings(),
            ),
            input: Input(
              entryPoints: [headerUri],
              include: (uri) => uri == headerUri,
              compilerOptions: ['-I${path.join(sdkPath!, 'include')}'],
              appendCompilerOptions: true,
            ),
            visitors: [
              Visitor(
                func: (node) => node.isIncluded = true,
                struct: (node) => node.isIncluded = true,
                typealias: (node) => node.isIncluded = TypealiasInclude.always,
              ),
            ],
          ),
        ),
      );
      final generated = nativeLibrary.generate();
      expect(generated, matches(RegExp(r'external void func1\(Object\? arg0')));
      expect(generated, contains('external Object? func2();'));
      expect(
        generated,
        matches(
          RegExp(
            r'typedef DartTypedef1Function = void Function\(Object\?\s*\);',
          ),
        ),
      );
    });
  }, skip: isFlutterTester);
}
