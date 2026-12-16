// Copyright (c) 2023, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';

import 'package:jni/jni.dart';
import 'package:test/test.dart';

import 'test_util/test_util.dart';

void main() {
  // Don't forget to initialize JNI.
  if (!Platform.isAndroid) {
    checkDylibIsUpToDate();
    spawnJvm();
  }
  run(testRunner: test);
}

void run({required TestRunnerCallback testRunner}) {
  JList<JString> testDataList(Arena arena) {
    return [
      '1'.toJString()..releasedBy(arena),
      '2'.toJString()..releasedBy(arena),
      '3'.toJString()..releasedBy(arena),
    ].toJList()
      ..releasedBy(arena);
  }

  JList<JString?> testNullableDataList(Arena arena) {
    return [
      '1'.toJString()..releasedBy(arena),
      '2'.toJString()..releasedBy(arena),
      null,
    ].toJList()
      ..releasedBy(arena);
  }

  testRunner('length get', () {
    using((arena) {
      final list = testDataList(arena);
      expect(list.size(), 3);
      expect(list.asDart().length, 3);
    });
  });
  testRunner('length set', () {
    using((arena) {
      final list = (<JString?>[
        '1'.toJString()..releasedBy(arena),
        '2'.toJString()..releasedBy(arena),
        '3'.toJString()..releasedBy(arena),
      ].toJList()
            ..releasedBy(arena))
          .asDart();
      list.length = 2;
      expect(list.length, 2);
      list.length = 3;
      expect(list.length, 3);
      expect(list.last, isNull);
    });
  });
  testRunner('[]', () {
    using((arena) {
      final list = testDataList(arena).asDart();
      expect(list[0].toDartString(releaseOriginal: true), '1');
      expect(list[1].toDartString(releaseOriginal: true), '2');
      expect(list[2].toDartString(releaseOriginal: true), '3');
    });
  });
  testRunner('nullable []', () {
    using((arena) {
      final list = testNullableDataList(arena).asDart();
      expect(list[0]!.toDartString(releaseOriginal: true), '1');
      expect(list[1]!.toDartString(releaseOriginal: true), '2');
      expect(list[2], isNull);
    });
  });
  testRunner('[]=', () {
    using((arena) {
      final list = testDataList(arena).asDart();
      expect(list[0].toDartString(releaseOriginal: true), '1');
      list[0] = '2'.toJString()..releasedBy(arena);
      expect(list[0].toDartString(releaseOriginal: true), '2');
    });
  });
  testRunner('nullable []=', () {
    using((arena) {
      final list = testNullableDataList(arena).asDart();
      expect(list[0]!.toDartString(releaseOriginal: true), '1');
      list[0] = '2'.toJString()..releasedBy(arena);
      expect(list[0]!.toDartString(releaseOriginal: true), '2');
      list[0] = null;
      expect(list[0], isNull);
    });
  });
  testRunner('add', () {
    using((arena) {
      final list = testDataList(arena).asDart();
      list.add('4'.toJString()..releasedBy(arena));
      expect(list.length, 4);
      expect(list[3].toDartString(releaseOriginal: true), '4');
    });
  });
  testRunner('nullable add', () {
    using((arena) {
      final list = testNullableDataList(arena).asDart();
      list.add('4'.toJString()..releasedBy(arena));
      expect(list.length, 4);
      expect(list[3]!.toDartString(releaseOriginal: true), '4');
      list.add(null);
      expect(list[3]!.toDartString(releaseOriginal: true), '4');
    });
  });
  testRunner('addAll', () {
    using((arena) {
      final list = testDataList(arena).asDart();
      final toAppend = testDataList(arena).asDart();
      list.addAll(toAppend);
      expect(list.length, 6);
      list.addAll(['4'.toJString()..releasedBy(arena)]);
      expect(list.length, 7);
    });
  });
  testRunner('clear, isEmpty, isNotEmpty', () {
    using((arena) {
      final list = testDataList(arena).asDart();
      expect(list.isNotEmpty, true);
      expect(list.isEmpty, false);
      list.clear();
      expect(list.isNotEmpty, false);
      expect(list.isEmpty, true);
    });
  });
  testRunner('contains', () {
    using((arena) {
      final list = testDataList(arena).asDart();
      expect((list as List<Object>).contains('1'), false);
      expect(list.contains('1'.toJString()..releasedBy(arena)), true);
      expect(list.contains('4'.toJString()..releasedBy(arena)), false);
    });
  });
  testRunner('nullable contains', () {
    using((arena) {
      final list = testNullableDataList(arena).asDart();
      expect((list as List<Object?>).contains('1'), false);
      expect(list.contains('1'.toJString()..releasedBy(arena)), true);
      expect(list.contains('4'.toJString()..releasedBy(arena)), false);
      expect(list.contains(null), true);
    });
  });
  testRunner('getRange', () {
    using((arena) {
      final list = testDataList(arena).asDart();
      final range = list.getRange(1, 2);
      expect(range.length, 1);
      expect(range.first.toDartString(releaseOriginal: true), '2');
    });
  });
  testRunner('indexOf', () {
    using((arena) {
      final list = testDataList(arena).asDart();
      expect((list as List<Object>).indexOf(1), -1);
      expect(list.indexOf('1'.toJString()..toDartString()), 0);
      expect(list.indexOf('2'.toJString()..toDartString()), 1);
      expect(list.indexOf('1'.toJString()..toDartString(), 1), -1);
      expect(list.indexOf('1'.toJString()..toDartString(), -1), 0);
    });
  });
  testRunner('nullable indexOf', () {
    using((arena) {
      final list = testNullableDataList(arena).asDart();
      expect((list as List<Object?>).indexOf(1), -1);
      expect(list.indexOf('1'.toJString()..toDartString()), 0);
      expect(list.indexOf('2'.toJString()..toDartString()), 1);
      expect(list.indexOf(null), 2);
      expect(list.indexOf('1'.toJString()..toDartString(), 1), -1);
      expect(list.indexOf('1'.toJString()..toDartString(), -1), 0);
    });
  });
  testRunner('lastIndexOf', () {
    using((arena) {
      final list = testDataList(arena).asDart();
      expect((list as List<Object>).lastIndexOf(1), -1);
      expect(list.lastIndexOf('1'.toJString()..toDartString()), 0);
      expect(list.lastIndexOf('2'.toJString()..toDartString()), 1);
      expect(list.lastIndexOf('3'.toJString()..toDartString()), 2);
      expect(list.lastIndexOf('3'.toJString()..toDartString(), 1), -1);
    });
  });
  testRunner('nullable lastIndexOf', () {
    using((arena) {
      final list = testNullableDataList(arena).asDart();
      expect((list as List<Object?>).lastIndexOf(1), -1);
      expect(list.lastIndexOf('1'.toJString()..toDartString()), 0);
      expect(list.lastIndexOf('2'.toJString()..toDartString()), 1);
      expect(list.lastIndexOf(null), 2);
      expect(list.lastIndexOf(null, 1), -1);
    });
  });
  testRunner('insert', () {
    using((arena) {
      final list = testDataList(arena).asDart();
      list.insert(1, '0'.toJString()..releasedBy(arena));
      expect(list.length, 4);
      expect(list[1].toDartString(releaseOriginal: true), '0');
    });
  });
  testRunner('insertAll', () {
    using((arena) {
      final list = testDataList(arena).asDart();
      final toInsert = testDataList(arena).asDart();
      list.insertAll(1, toInsert);
      expect(list[1].toDartString(releaseOriginal: true), '1');
      expect(list.length, 6);
      list.insertAll(1, ['4'.toJString()..releasedBy(arena)]);
      expect(list.length, 7);
      expect(list[1].toDartString(releaseOriginal: true), '4');
    });
  });
  testRunner('iterator', () {
    using((arena) {
      final list = testDataList(arena).asDart();
      final it = list.iterator;
      expect(it.moveNext(), true);
      expect(it.current.toDartString(releaseOriginal: true), '1');
      expect(it.moveNext(), true);
      expect(it.current.toDartString(releaseOriginal: true), '2');
      expect(it.moveNext(), true);
      expect(it.current.toDartString(releaseOriginal: true), '3');
      expect(it.moveNext(), false);
    });
  });
  testRunner('remove', () {
    using((arena) {
      final list = testDataList(arena).asDart();
      expect(list.remove('3'.toJString()..releasedBy(arena)), true);
      expect(list.length, 2);
      expect(list.remove('4'.toJString()..releasedBy(arena)), false);
      // ignore: collection_methods_unrelated_type
      expect(list.remove(1), false);
    });
  });
  testRunner('nullable remove', () {
    using((arena) {
      final list = testNullableDataList(arena).asDart();
      expect(list.remove('3'.toJString()..releasedBy(arena)), false);
      expect(list.length, 3);
      expect(list.remove(null), true);
      expect(list.length, 2);
      // ignore: collection_methods_unrelated_type
      expect(list.remove(1), false);
    });
  });
  testRunner('removeAt', () {
    using((arena) {
      final list = testDataList(arena).asDart();
      expect(list.removeAt(0).toDartString(releaseOriginal: true), '1');
      expect(list.removeAt(1).toDartString(releaseOriginal: true), '3');
    });
  });
  testRunner('removeRange', () {
    using((arena) {
      final list = testDataList(arena).asDart();
      list.removeRange(0, 2);
      expect(list.single.toDartString(releaseOriginal: true), '3');
    });
  });
  testRunner('==, hashCode', () {
    using((arena) {
      final a = testDataList(arena).asDart();
      final b = testDataList(arena).asDart();
      expect(a.hashCode, isNot(b.hashCode));
      expect(a, b);
      expect(a == b, isFalse);
    });
  });
  testRunner('toSet', () {
    using((arena) {
      final list = testDataList(arena).asDart();
      final set = list.toSet();
      expect(set.length, 3);
    });
  });
  testRunner('[]= / length= / removeRange / clear / insert do not leak', () {
    using((arena) {
      final (jlist, refs) = makeTrackedJList(['a', 'b', 'c', 'd', 'e'], arena);
      jlist.releasedBy(arena);
      final list = jlist.asDart();
      'x'.toJString().use((x) => list[0] = x);
      expectCollected([refs[0]]);
      list.length = 4;
      expectCollected([refs[4]]);
      'y'.toJString().use((y) => list.insert(1, y));
      expect(list.length, 5);
      list.removeRange(2, 4);
      expectCollected([refs[1], refs[2]]);
      expect('b'.toJString().use(list.contains), isFalse);
      expect('d'.toJString().use(list.remove), isTrue);
      expectCollected([refs[3]]);
      list.clear();
      expect(list.isEmpty, isTrue);
    });
  });
  testRunner('indexOf / lastIndexOf edge cases do not leak', () {
    using((arena) {
      final (jlist, refs) = makeTrackedJList(['a', 'b', 'a'], arena);
      final listRef = makeWeakRef(jlist, arena);
      jlist.use((jlist) {
        final list = jlist.asDart();
        'a'.toJString().use((a) {
          expect(list.indexOf(a, -5), 0);
          expect(list.indexOf(a, 1), 2);
          expect(list.indexOf(a, 3), -1);
          expect(list.lastIndexOf(a, -1), -1);
          expect(list.lastIndexOf(a, 1), 0);
          expect(list.lastIndexOf(a, 10), 2);
        });
        final List<Object?> asObjList = list;
        expect(asObjList.indexOf(123), -1);
        expect(asObjList.indexOf(null), -1);
        expect(asObjList.lastIndexOf(123), -1);
        expect(asObjList.lastIndexOf(null), -1);
      });
      expectCollected([listRef, ...refs]);
      <JString>[].toJList().use((empty) {
        final list = empty.asDart();
        'a'.toJString().use((a) {
          expect(list.indexOf(a), -1);
          expect(list.lastIndexOf(a), -1);
        });
      });
    });
  });
  testRunner('addAll and insertAll including self-insertion do not leak', () {
    using((arena) {
      final (jlist, refs) = makeTrackedJList(['a', 'b'], arena);
      final listRef = makeWeakRef(jlist, arena);
      jlist.use((jlist) {
        final list = jlist.asDart();
        list.addAll(list);
        expect(list.length, 4);
        list.insertAll(1, list);
        expect(list.length, 8);
        'z'.toJString().use((z) => list.insertAll(0, [z].where((_) => true)));
        expect(list.length, 9);
        expect(list[0].toDartString(releaseOriginal: true), 'z');
        expect(() => list.insertAll(-1, const []), throwsRangeError);
        expect(() => list.insertAll(10, const []), throwsRangeError);
      });
      expectCollected([listRef, ...refs]);
    });
  });
  testRunner('toString does not leak and handles null and self-reference', () {
    using((arena) {
      final (jlist, refs) = makeTrackedJList(['a', 'b'], arena);
      final listRef = makeWeakRef(jlist, arena);
      jlist.use((jlist) => expect(jlist.asDart().toString(), '[a, b]'));
      expectCollected([listRef, ...refs]);

      expect(testNullableDataList(arena).asDart().toString(), '[1, 2, null]');

      final self = <JObject>[].toJList()..releasedBy(arena);
      self.add(self);
      expect(self.asDart().toString(), '[(this Collection)]');
    });
  });
  testRunner('toJList releases allocated JArrayList if iterable throws', () {
    using((arena) {
      late final JObject elemRef;
      Iterable<JString> throwing() sync* {
        final s = 'first'.toJString();
        elemRef = makeWeakRef(s, arena);
        try {
          yield s;
        } finally {
          s.release();
        }
        throw StateError('boom');
      }

      expect(() => throwing().toJList(), throwsStateError);
      expectCollected([elemRef]);
    });
  });
}
