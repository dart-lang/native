// Copyright (c) 2022, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

// Objective C support is only available on mac.
@TestOn('mac-os')
import 'dart:ffi';
import 'dart:io';

import 'package:path/path.dart' as path;
import 'package:test/test.dart';
import '../test_utils.dart';
import 'swift_class_test_bindings.g.dart';
import 'util.dart';

void main() {
  group('swift_class_test', () {
    test('Renamed class', () {
      final swiftObject = MySwiftClass();
      expect(swiftObject.getValue(), 123);
      swiftObject.setValueWithX(456);
      expect(swiftObject.getValue(), 456);
    });

    test('Swift protocol conformsTo', () {
      final swiftObject = MySwiftClass();
      expect(MySwiftProtocol.conformsTo(swiftObject), isTrue);
    });

    test('No symbols with dots in generated bindings', () {
      final file = File(
        path.join(
          packagePathForTests,
          'test',
          'native_objc_test',
          'swift_class_test_bindings.g.dart',
        ),
      );
      final contents = file.readAsStringSync();
      for (final line in contents.split('\n')) {
        expect(line, isNot(contains(RegExp(r"symbol:.*\."))));
      }
    }, skip: !Platform.isMacOS);
  });
}
