// Copyright (c) 2022, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';

import 'package:ffigen/ffigen.dart'
    show DartOutput, FfiGenerator, Input, Output;
import 'package:ffigen/src/code_generator.dart';
import 'package:ffigen/src/header_parser.dart' show parse;
import 'package:ffigen/src/strings.dart' as strings;
import 'package:logging/logging.dart';
import 'package:test/test.dart';

import '../test_utils.dart';

void main() {
  group('exclude_all_by_default', () {
    test('exclude_all_by_default test flag false', () {
      final config = testConfig('''
${strings.name}: 'NativeLibrary'
${strings.description}: 'exclude_all_by_default test'
${strings.output}: 'unused'
${strings.excludeAllByDefault}: false
${strings.headers}:
  ${strings.entryPoints}:
    - '${absPath('test/config_tests/exclude_all_by_default.h')}'
''');

      final library = parse(testContext(config));
      expect(library.getBinding('func'), isA<Func>());
      expect(library.getBinding('Struct'), isA<Struct>());
      expect(library.getBinding('Union'), isA<Union>());
      expect(library.getBinding('global'), isA<Global>());
      expect(library.getBinding('MACRO'), isA<MacroConstant>());
      expect(library.getBinding('Enum'), isA<EnumClass>());
      expect(library.getBinding('unnamedEnum'), isA<UnnamedEnumConstant>());
    });

    test('exclude_all_by_default test flag true', () {
      final config = testConfig('''
${strings.name}: 'NativeLibrary'
${strings.description}: 'exclude_all_by_default test'
${strings.output}: 'unused'
${strings.excludeAllByDefault}: true
${strings.headers}:
  ${strings.entryPoints}:
    - '${absPath('test/config_tests/exclude_all_by_default.h')}'
''');

      final library = parse(testContext(config));
      expect(() => library.getBinding('func'), throwsException);
      expect(() => library.getBinding('Struct'), throwsException);
      expect(() => library.getBinding('Union'), throwsException);
      expect(() => library.getBinding('global'), throwsException);
      expect(() => library.getBinding('MACRO'), throwsException);
      expect(() => library.getBinding('Enum'), throwsException);
      expect(() => library.getBinding('unnamedEnum'), throwsException);
    });

    test(
      'empty visitors logs SEVERE error and generates no bindings',
      () async {
        final tempDir = Directory.systemTemp.createTempSync(
          'empty_visitors_test_',
        );
        addTearDown(() => tempDir.deleteSync(recursive: true));

        final outFile = File('${tempDir.path}/out.dart');
        final records = <LogRecord>[];
        final logger = Logger.detached('empty_visitors_test')
          ..level = Level.ALL;
        logger.onRecord.listen(records.add);

        final generator = FfiGenerator(
          output: Output(dart: DartOutput(path: outFile.uri)),
          input: Input(
            entryPoints: [
              Uri.file(absPath('test/config_tests/exclude_all_by_default.h')),
            ],
          ),
          visitors: const [],
        );

        await generator.generate(logger: logger);

        final severeLogs = records
            .where((r) => r.level == Level.SEVERE)
            .map((r) => r.message)
            .toList();
        expect(severeLogs, contains(contains('No visitors were provided')));

        expect(outFile.existsSync(), isTrue);
        final generated = outFile.readAsStringSync();
        for (final decl in [
          'func',
          'Struct',
          'Union',
          'global',
          'MACRO',
          'Enum',
          'unnamedEnum',
        ]) {
          expect(generated, isNot(contains(decl)));
        }
      },
    );
  });
}
