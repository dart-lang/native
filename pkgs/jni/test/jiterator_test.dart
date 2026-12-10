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
      final list = [
        '1'.toJString()..releasedBy(arena),
        '2'.toJString()..releasedBy(arena),
      ].toJList()
        ..releasedBy(arena);
      final jIterator = list.iterator()!;
      final dartIterator = jIterator.asDart();
      final items = <String>[];
      while (dartIterator.moveNext()) {
        items.add(dartIterator.current!.toDartString(releaseOriginal: true));
      }
      expect(items, ['1', '2']);
      jIterator.release();
    });
  });

  testRunner('moveNext after exhaustion returns false without throwing', () {
    using((arena) {
      final list = [
        '1'.toJString()..releasedBy(arena),
      ].toJList()
        ..releasedBy(arena);
      final iterator = list.asDart().iterator;
      expect(iterator.moveNext(), isTrue);
      iterator.current.release();
      expect(iterator.moveNext(), isFalse);
      expect(iterator.moveNext(), isFalse);
    });
  });
}
