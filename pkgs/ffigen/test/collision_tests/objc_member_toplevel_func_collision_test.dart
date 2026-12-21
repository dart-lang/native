// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

// Objective C support is only available on mac.
@TestOn('mac-os')
library;

import 'dart:io';

import 'package:ffigen/src/config_provider.dart';
import 'package:ffigen/src/config_provider/public_ast.dart' as public_ast;
import 'package:ffigen/src/header_parser.dart' as parser;
import 'package:path/path.dart' as path;
import 'package:test/test.dart';

import '../test_utils.dart';

// The top-level functions that the ObjC methods share names with.
const _functions = {'FindClass', 'ChildFunc', 'CategoryFunc', 'ProtocolFunc'};

// ObjC methods and params can share a name with a top-level function or
// global, but must still avoid shadowing type names.
// https://github.com/dart-lang/native/issues/2850
void main() {
  group('objc_member_toplevel_func_collision_test', () {
    late final String bindings;

    setUpAll(() async {
      final context = testContext(
        FfiGenerator(
          output: Output(
            dart: DartOutput(path: Uri.file('unused')),
            style: const NativeExternalBindings(assetId: 'test'),
          ),
          objectiveC: const ObjectiveC(),
          visitors: [
            public_ast.Visitor(
              func: (node) =>
                  node.isIncluded = _functions.contains(node.originalName),
              global: (node) =>
                  node.isIncluded = node.originalName == 'Version',
              struct: (node) => node.isIncluded = node.originalName == 'Other',
              objCInterface: (node) => node.isIncluded = node.originalName
                  .startsWith('ObjCCollision'),
              objCCategory: (node) =>
                  node.isIncluded = node.originalName.contains('ObjCCollision'),
              objCProtocol: (node) => node.isIncluded = node.originalName
                  .startsWith('ObjCCollision'),
            ),
          ],
          input: Input(
            entryPoints: [
              Uri.file(
                path.join(
                  packagePathForTests,
                  'test',
                  'collision_tests',
                  'objc_member_toplevel_func_collision.h',
                ),
              ),
            ],
          ),
        ),
      );
      final library = parser.parse(context);

      final file = File(
        path.join(context.tmpDir, 'objc_member_toplevel_func_collision.dart'),
      );
      addTearDown(() {
        if (file.existsSync()) file.deleteSync();
      });
      await library.generateFile(file);
      // This also checks that no method shadows a private helper (eg `_sel_*`)
      // that its body refers to.
      expectNoAnalysisErrors(file.path);
      bindings = file.readAsStringSync().replaceAll('\r', '');
    });

    // Each method is documented with its selector, followed by the method.
    Matcher hasMethod(String selector, String signature) => contains(
      RegExp(
        '/// ${RegExp.escape(selector)}\\n\\s+${RegExp.escape(signature)}',
      ),
    );

    test('root interface methods keep their names', () {
      expect(bindings, hasMethod('FindClass', 'void FindClass() {'));
      expect(bindings, hasMethod('Version', 'int Version() {'));
    });

    test('subclass methods keep their names', () {
      expect(bindings, hasMethod('ChildFunc', 'void ChildFunc() {'));
    });

    test('category methods keep their names', () {
      expect(bindings, hasMethod('CategoryFunc', 'void CategoryFunc() {'));
    });

    test('protocol methods keep their names', () {
      expect(bindings, hasMethod('ProtocolFunc', 'void ProtocolFunc() {'));
    });

    test('method params keep their names', () {
      expect(
        bindings,
        hasMethod('useParam:', 'void useParam(int FindClass) {'),
      );
    });

    test('methods named after a type are still renamed', () {
      expect(bindings, hasMethod('Other', r'int Other$1() {'));
    });

    test('nothing else is renamed', () {
      for (final name in [
        'FindClass',
        'Version',
        'ChildFunc',
        'CategoryFunc',
        'ProtocolFunc',
      ]) {
        expect(bindings, isNot(contains('$name\$')), reason: name);
      }
    });
  });
}
