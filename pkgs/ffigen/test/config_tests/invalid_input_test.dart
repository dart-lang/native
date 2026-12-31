// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

// Regression test for https://github.com/dart-lang/native/issues/3845.

import 'dart:io';

import 'package:ffigen/ffigen.dart';
import 'package:ffigen/src/header_parser.dart' show HeaderParserException;
import 'package:path/path.dart' as path;
import 'package:test/test.dart';

import '../test_utils.dart';

void main() {
  late Directory tempDir;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('ffigen_invalid_input_test');
  });

  tearDown(() {
    tempDir.deleteSync(recursive: true);
  });

  Uri tempFile(String name) => Uri.file(path.join(tempDir.path, name));

  Uri writeHeader(String contents) {
    final header = tempFile('test.h');
    File.fromUri(header).writeAsStringSync(contents);
    return header;
  }

  /// Runs the generator, and returns the generated bindings.
  Future<String> generate(Input input, {String? assetId}) async {
    final bindings = tempFile('bindings.g.dart');
    await FfiGenerator(
      input: input,
      output: Output(
        dart: DartOutput(path: bindings),
        style: NativeExternalBindings(assetId: assetId),
      ),
      visitors: [Visitor(func: (node) => node.isIncluded = true)],
    ).generate(logger: createTestLogger());
    return File.fromUri(bindings).readAsStringSync();
  }

  group('assetId', () {
    test('package URI', () async {
      final input = Input(entryPoints: [writeHeader('int foo(int a);')]);
      expect(
        await generate(input, assetId: 'package:my_package/src/foo.g.dart'),
        contains("DefaultAsset('package:my_package/src/foo.g.dart')"),
      );
    });

    for (final assetId in [
      '',
      'foo.g.dart',
      'my_package/foo.g.dart',
      'package:',
      'package:my_package',
      'package:my_package/',
      'package:my_package/foo.g.dart ',
      'package:my-package/foo.g.dart',
      'package:1package/foo.g.dart',
      r'package:my_package\bindings.g.dart',
      'package:/my_package/foo.g.dart',
      'package://host/my_package/foo.g.dart',
      'file:///my_package/foo.g.dart',
    ]) {
      test('"$assetId" throws', () async {
        final input = Input(entryPoints: [writeHeader('int foo(int a);')]);
        await expectLater(
          generate(input, assetId: assetId),
          throwsA(
            isA<ArgumentError>().having(
              (e) => e.toString(),
              'message',
              contains('CBuilder.library'),
            ),
          ),
        );
      });
    }
  });

  group('source errors', () {
    Matcher throwsHeaderParserException(Object message) => throwsA(
      isA<HeaderParserException>().having((e) => e.message, 'message', message),
    );

    test('missing header throws with ignoreSourceErrors', () async {
      final input = Input(
        entryPoints: [
          writeHeader('''
#include "does_not_exist.h"
missing_t foo(missing_t a);
'''),
        ],
        ignoreSourceErrors: true,
      );
      await expectLater(
        generate(input),
        throwsHeaderParserException(
          allOf(
            contains('headers were not found'),
            isNot(contains('appendCompilerOptions')),
          ),
        ),
      );
    });

    test('missing header after replacing default options throws', () async {
      final input = Input(
        entryPoints: [
          writeHeader('''
#include <stdint.h>
int64_t foo(int64_t a);
'''),
        ],
        compilerOptions: ['-nostdinc'],
        ignoreSourceErrors: true,
      );
      await expectLater(
        generate(input),
        throwsHeaderParserException(contains('appendCompilerOptions')),
      );
    });

    test('other errors are ignored with ignoreSourceErrors', () async {
      // Clang gives up with a fatal error after too many errors.
      final header = writeHeader('''
int foo(int a);
${List.generate(100, (i) => 'unknown$i bar$i();').join('\n')}
''');
      expect(
        await generate(Input(entryPoints: [header], ignoreSourceErrors: true)),
        contains('external int foo('),
      );
    });

    test('a fatal #error mentioning file not found is ignored', () async {
      final header = writeHeader('''
int foo(int a);
#error file not found in configuration
''');
      final input = Input(
        entryPoints: [header],
        compilerOptions: ['-Wfatal-errors'],
        ignoreSourceErrors: true,
      );
      expect(await generate(input), contains('external int foo('));
    });

    test('entry point that does not exist throws', () async {
      final header = tempFile('does_not_exist.h');
      await expectLater(
        generate(Input(entryPoints: [header])),
        throwsHeaderParserException(contains(header.toFilePath())),
      );
    });
  });
}
