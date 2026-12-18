// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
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
  testRunner('JIterator.asDart does not double-release caller-owned JIterator',
      () {
    using((arena) {
      final (list, _) = makeTrackedJList(['1', '2'], arena);
      list.releasedBy(arena);
      final jIterator = list.iterator()!;
      final dartIterator = jIterator.asDart();
      final items = <String>[];
      while (dartIterator.moveNext()) {
        items.add(dartIterator.current!.toDartString(releaseOriginal: true));
      }
      expect(items, ['1', '2']);
      jIterator.release();

      // Also does not double-release when moveNext throws.
      final throwingItr = list.iterator()!;
      final throwingDartItr = throwingItr.asDart();
      '3'.toJString().use(list.add);
      expect(throwingDartItr.moveNext, throwsA(isA<JThrowable>()));
      expect(throwingDartItr.moveNext(), isFalse);
      throwingItr.release();
    });
  });

  testRunner('moveNext after exhaustion returns false without throwing', () {
    using((arena) {
      final (list, _) = makeTrackedJList(['1'], arena);
      list.releasedBy(arena);
      final iterator = list.asDart().iterator;
      expect(iterator.moveNext(), isTrue);
      iterator.current.release();
      expect(iterator.moveNext(), isFalse);
      expect(iterator.moveNext(), isFalse);
    });
  });

  testRunner('collection iterator releases JIterator on exhaustion and throw',
      () {
    using((arena) {
      final (list, elemRefs) = makeTrackedJList(['a', 'b'], arena);
      final listRef = makeWeakRef(list, arena);
      list.use((list) {
        final itr = list.asDart().iterator;
        while (itr.moveNext()) {
          itr.current.release();
        }
      });
      expectCollected([listRef, ...elemRefs]);
    });

    using((arena) {
      final (list, elemRefs) = makeTrackedJList(['a', 'b'], arena);
      final listRef = makeWeakRef(list, arena);
      list.use((list) {
        final itr = list.asDart().iterator;
        expect(itr.moveNext(), isTrue);
        itr.current.release();
        'c'.toJString().use(list.add);
        expect(itr.moveNext, throwsA(isA<JThrowable>()));
        expect(itr.moveNext(), isFalse);
      });
      expectCollected([listRef, ...elemRefs]);
    });
  });
}
