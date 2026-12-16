// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';

import 'package:jni/jni.dart';
import 'package:test/test.dart';

import 'test_util/test_util.dart';

void main() {
  if (!Platform.isAndroid) {
    checkDylibIsUpToDate();
    spawnJvm();
  }
  run(testRunner: test);
}

void run({required TestRunnerCallback testRunner}) {
  group('Method, Field, and Constructor Lookup Failure Tests', () {
    testRunner(
      'Non-existent constructorId throws NoSuchMethodError or JThrowable',
      () {
        final stringClass = JClass.forName('java/lang/String');
        expect(
          () => stringClass.constructorId('java/lang/String', '(I)V'),
          throwsA(anyOf(isA<NoSuchMethodError>(), isA<JThrowable>())),
        );
        stringClass.release();
      },
    );

    testRunner(
      'Non-existent instanceMethodId throws NoSuchMethodError or JThrowable',
      () {
        final stringClass = JClass.forName('java/lang/String');
        expect(
          () => stringClass.instanceMethodId(
            'java/lang/String',
            'nonExistentMethod',
            '()V',
          ),
          throwsA(anyOf(isA<NoSuchMethodError>(), isA<JThrowable>())),
        );
        stringClass.release();
      },
    );

    testRunner(
      'Non-existent staticMethodId throws NoSuchMethodError or JThrowable',
      () {
        final stringClass = JClass.forName('java/lang/String');
        expect(
          () => stringClass.staticMethodId(
            'java/lang/String',
            'nonExistentStaticMethod',
            '()V',
          ),
          throwsA(anyOf(isA<NoSuchMethodError>(), isA<JThrowable>())),
        );
        stringClass.release();
      },
    );

    testRunner(
      'Non-existent instanceFieldId throws NoSuchMethodError or JThrowable',
      () {
        final stringClass = JClass.forName('java/lang/String');
        expect(
          () => stringClass.instanceFieldId(
            'java/lang/String',
            'nonExistentField',
            'I',
          ),
          throwsA(anyOf(isA<NoSuchMethodError>(), isA<JThrowable>())),
        );
        stringClass.release();
      },
    );

    testRunner(
      'Non-existent staticFieldId throws NoSuchMethodError or JThrowable',
      () {
        final stringClass = JClass.forName('java/lang/String');
        expect(
          () => stringClass.staticFieldId(
            'java/lang/String',
            'nonExistentStaticField',
            'I',
          ),
          throwsA(anyOf(isA<NoSuchMethodError>(), isA<JThrowable>())),
        );
        stringClass.release();
      },
    );

    testRunner(
      'Mismatched className triggers debug assert without leaking exceptions',
      () {
        final stringClass = JClass.forName('java/lang/String');
        // Valid declaring superinterface succeeds.
        expect(
          () => stringClass.instanceMethodId(
            'java/lang/CharSequence',
            'length',
            '()I',
          ),
          returnsNormally,
        );
        if (assertsEnabled) {
          // Non-existent className fails cleanly with AssertionError.
          expect(
            () => stringClass.instanceMethodId(
              'java/lang/NoSuchClass',
              'length',
              '()I',
            ),
            throwsA(isA<AssertionError>()),
          );
          // Unrelated class fails assignability check.
          expect(
            () => stringClass.instanceMethodId(
              'java/lang/Integer',
              'length',
              '()I',
            ),
            throwsA(isA<AssertionError>()),
          );
          // Supertype that does not declare the member fails member check.
          expect(
            () => stringClass.instanceMethodId(
              'java/lang/Object',
              'length',
              '()I',
            ),
            throwsA(isA<AssertionError>()),
          );
        }
        // Subsequent lookup succeeds (no leaked pending JNI exception).
        expect(
          () =>
              stringClass.instanceMethodId('java/lang/String', 'length', '()I'),
          returnsNormally,
        );
        stringClass.release();
      },
    );
  });
}
