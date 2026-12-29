// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';

import 'package:ffigen/ffigen.dart';
import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory root;
  late Directory systemTemp;
  late FfiGenerator generator;

  setUp(() {
    root = Directory.systemTemp.createTempSync('ffigen_temp_dir_test_');
    systemTemp = Directory(p.join(root.path, 'system_temp'))..createSync();
    final header = File(p.join(root.path, 'answer.h'))
      ..writeAsStringSync('#define ANSWER 42\n');
    generator = FfiGenerator(
      output: Output(
        dart: DartOutput(path: Uri.file(p.join(root.path, 'answer.dart'))),
      ),
      input: Input(entryPoints: [header.uri]),
      visitors: [Visitor(macroConstant: (node) => node.isIncluded = true)],
    );
  });
  tearDown(() => root.deleteSync(recursive: true));

  Future<T> withSystemTemp<T>(Future<T> Function() body) =>
      IOOverrides.runZoned(body, getSystemTempDirectory: () => systemTemp);

  final logger = Logger.detached('temp_dir_test')..level = Level.OFF;

  test('generate deletes its temp directory', () async {
    await withSystemTemp(() => generator.generate(logger: logger));
    expect(
      File(p.join(root.path, 'answer.dart')).readAsStringSync(),
      contains('ANSWER = 42'),
    );
    expect(systemTemp.listSync(), isEmpty);
  });

  test('dumpApi deletes its temp directory', () async {
    await withSystemTemp(() => generator.dumpApi(logger: logger));
    expect(systemTemp.listSync(), isEmpty);
  });
}
