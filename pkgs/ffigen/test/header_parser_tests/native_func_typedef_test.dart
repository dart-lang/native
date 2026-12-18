// Copyright (c) 2020, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'package:ffigen/src/code_generator.dart';
import 'package:ffigen/src/header_parser.dart' as parser;
import 'package:ffigen/src/strings.dart' as strings;
import 'package:test/test.dart';

import '../test_utils.dart';

late Library actual;
void main() {
  group('native_func_typedef_test', () {
    setUpAll(() {
      actual = parser.parse(
        testContext(
          testConfig('''
${strings.name}: 'NativeLibrary'
${strings.description}: 'Native Func Typedef Test.'
${strings.output}: 'unused'
${strings.headers}:
  ${strings.entryPoints}:
    - '${absPath('test/header_parser_tests/native_func_typedef.h')}'
        '''),
        ),
      );
    });

    test('Remove deeply nested unsupported types', () {
      expect(
        () => actual.getBindingAsString('funcNestedUnimplemented'),
        throwsA(const TypeMatcher<NotFoundException>()),
      );
    });

    test('Expected bindings', () async {
      final context = testContext();
      await matchLibraryWithExpected(
        context,
        actual,
        'header_parser_native_func_typedef_test_output.dart',
        [
          'test',
          'header_parser_tests',
          'expected_bindings',
          '_expected_native_func_typedef_bindings.g.dart',
        ],
      );
    });

    test('Zero-parameter function pointer native type includes (void)', () {
      final typealias = actual.bindings.whereType<Typealias>().firstWhere(
        (t) => t.name == 'VoidFuncPointer',
      );
      final nativeFunc = typealias.type as PointerType;
      final funcType = (nativeFunc.child as NativeFunc).type;
      expect(
        funcType.getNativeType(testContext(), varName: 'ptr'),
        'void (*ptr)(void)',
      );
    });
  });
}
