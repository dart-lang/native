// Copyright (c) 2025, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

@TestOn('mac-os')
@Timeout(Duration(minutes: 2))
library;

import 'dart:ffi';

import 'package:objective_c/objective_c.dart';
import 'package:test/test.dart';

import 'classes_bindings.g.dart';
import 'util.dart';

void main() {
  group('Classes', () {
    setUpAll(() async {
      final gen = TestGenerator('classes');
      await gen.generateAndVerifyBindings();
      DynamicLibrary.open(gen.dylibFile);
    });

    test('method invocation', () {
      final testClass = TestClassWrapper.create();
      final testOtherClass = testClass.myMethod();
      expect(testOtherClass.times10WithX(123), 1230);
    });

    test('weak property', () {
      final testClass = TestClassWrapper.create();
      expect(testClass.weakProperty, isNull);

      final other = TestOtherClassWrapper()..value = 123;
      testClass.weakProperty = other;
      final readBack = autoReleasePool(() => testClass.weakProperty);
      expect(readBack, isNotNull);
      expect(readBack!.value, 123);

      // Keep `other` alive while it is only weakly referenced.
      expect(other.value, 123);

      testClass.weakProperty = null;
      expect(testClass.weakProperty, isNull);

      autoReleasePool(() {
        final temporary = TestOtherClassWrapper()..value = 456;
        testClass.weakProperty = temporary;

        final readTemporary = testClass.weakProperty;
        expect(readTemporary, isNotNull);
        expect(readTemporary!.value, 456);

        readTemporary.ref.release();
        temporary.ref.release();
      });
      expect(testClass.weakProperty, isNull);
    });

    test('unowned property', () {
      final testClass = TestClassWrapper.create();

      final initial = autoReleasePool(() => testClass.unownedProperty);
      expect(initial.value, 42);

      final replacement = TestOtherClassWrapper()..value = 99;
      testClass.unownedProperty = replacement;

      final updated = autoReleasePool(() => testClass.unownedProperty);
      expect(updated.value, 99);
      expect(initial.value, 42);

      // Keep replacement strongly held until after reading unownedProperty.
      expect(replacement.value, 99);
    });
  });
}
