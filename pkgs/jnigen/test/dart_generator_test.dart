// Copyright (c) 2023, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';

import 'package:jnigen/jnigen.dart';
import 'package:jnigen/src/bindings/dart_generator.dart';
import 'package:jnigen/src/bindings/linker.dart';
import 'package:jnigen/src/bindings/renamer.dart';
import 'package:jnigen/src/elements/elements.dart' as ast;
import 'package:test/test.dart';

import 'test_util/test_util.dart';

void main() async {
  await checkLocallyBuiltDependencies();

  test('OutsideInBuffer', () {
    final buffer = OutsideInBuffer();
    buffer.appendLeft('f(');
    buffer.prependRight('x)');
    buffer.appendLeft('g(');
    buffer.prependRight('y) + ');
    expect(buffer.toString(), 'f(g(y) + x)');
  });

  group('escapeDartString', () {
    test('leaves ordinary text unchanged', () {
      expect(
        escapeDartString('Use another method instead.'),
        'Use another method instead.',
      );
    });

    test('escapes backspace', () {
      expect(
        escapeDartString('\b'),
        r'\b',
      );
    });

    test('escapes newline', () {
      expect(
        escapeDartString('\n'),
        r'\n',
      );
    });

    test('escapes form feed', () {
      expect(
        escapeDartString('\f'),
        r'\f',
      );
    });

    test('escapes vertical tab', () {
      expect(
        escapeDartString('\v'),
        r'\v',
      );
    });

    test('escapes carriage return', () {
      expect(
        escapeDartString('\r'),
        r'\r',
      );
    });

    test('escapes tab', () {
      expect(
        escapeDartString('\t'),
        r'\t',
      );
    });

    test('escapes single quote', () {
      expect(
        escapeDartString("'"),
        r"\'",
      );
    });

    test('escapes backslash', () {
      expect(
        escapeDartString('\\'),
        r'\\',
      );
    });

    test('escapes dollar sign', () {
      expect(
        escapeDartString(r'$'),
        r'\$',
      );
    });

    test('preserves unicode text', () {
      expect(
        escapeDartString('Deprecated café'),
        'Deprecated café',
      );
    });

    test('escapes mixed text correctly', () {
      expect(
        escapeDartString('Hello\nWorld\t\$100'),
        r'Hello\nWorld\t\$100',
      );
    });
  });

  group('dart format failures', () {
    Future<DartFormatException> formatFailure({
      required String tempDirPrefix,
      required String preamble,
    }) async {
      final tempDirectory = Directory.systemTemp.createTempSync(tempDirPrefix);
      addTearDown(() => tempDirectory.deleteSync(recursive: true));

      final config = JniGenerator(
        input: Input(classes: []),
        output: Output(
          dart: DartOutput(
            path: tempDirectory.uri.resolve('bindings.dart'),
            structure: OutputStructure.singleFile,
          ),
          preamble: preamble,
        ),
      );
      final classes = ast.Classes({
        'Foo': ast.ClassDecl(
          binaryName: 'Foo',
          declKind: ast.DeclKind.classKind,
          superclass: ast.DeclaredType.object,
        ),
      });
      await classes.accept(Linker(config));
      classes.accept(Renamer(config));

      try {
        await classes.accept(DartGenerator(config));
      } on DartFormatException catch (e) {
        return e;
      }
      fail('Expected dart format to fail.');
    }

    test('suggests a newer SDK version for extension types', () async {
      final e = await formatFailure(
        tempDirPrefix: 'jnigen_dart_format_test_',
        preamble: '// @dart=3.0',
      );
      expect(e.message, contains('exit code 65'));
      expect(e.message, contains("'inline-class'"));
      expect(e.message, contains('sdk: ^3.3.0'));
      expect(e.message, isNot(contains('report a bug')));
    });

    test('reports other failures as a bug', () async {
      // The file path is part of the dart format output, so a path that
      // contains inline-class must not be mistaken for the language feature.
      final e = await formatFailure(
        tempDirPrefix: 'jnigen_inline-class_test_',
        preamble: 'class {',
      );
      expect(e.message, contains('exit code 65'));
      expect(e.message, contains('Could not format'));
      expect(e.message, contains('report a bug'));
      expect(e.message, isNot(contains('sdk: ^3.3.0')));
    });
  });
}
