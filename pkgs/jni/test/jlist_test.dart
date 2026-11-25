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

  group('global reference leaks', () {
    testRunner('operator []= does not leak replaced element', () {
      using((arena) {
        final oldElem = 'old-list-element'.toJString();
        final oldElemWeakRef = makeWeakRef(oldElem, arena);
        final newElem = 'new-list-element'.toJString();
        final jlist = [oldElem].toJList()..releasedBy(arena);
        oldElem.release();

        expect(isJavaObjectCollected(oldElemWeakRef), isFalse);

        final list = jlist.asDart();
        list[0] = newElem;
        newElem.release();

        expect(
          isJavaObjectCollected(oldElemWeakRef),
          isTrue,
          reason: '_JListAdapter.operator []= leaked the replaced element '
              'global reference',
        );
      });
    });

    testRunner('length= shrinking does not leak removed elements', () {
      using((arena) {
        final elem1 = 'shrink-elem-1'.toJString();
        final elem2 = 'shrink-elem-2'.toJString();
        final elem2WeakRef = makeWeakRef(elem2, arena);
        final jlist = [elem1, elem2].toJList()..releasedBy(arena);
        elem1.release();
        elem2.release();

        expect(isJavaObjectCollected(elem2WeakRef), isFalse);

        jlist.asDart().length = 1;

        expect(
          isJavaObjectCollected(elem2WeakRef),
          isTrue,
          reason: '_JListAdapter.length= leaked removed element global '
              'reference',
        );
      });
    });

    testRunner('clear does not leak removed elements', () {
      using((arena) {
        final elem = 'clear-list-element'.toJString();
        final elemWeakRef = makeWeakRef(elem, arena);
        final jlist = [elem].toJList()..releasedBy(arena);
        elem.release();

        expect(isJavaObjectCollected(elemWeakRef), isFalse);

        jlist.asDart().clear();

        expect(
          isJavaObjectCollected(elemWeakRef),
          isTrue,
          reason: '_JListAdapter.clear leaked removed element global reference',
        );
      });
    });

    testRunner('remove does not leak elements', () {
      using((arena) {
        final elem1 = 'remove-elem-1'.toJString();
        final elem1WeakRef = makeWeakRef(elem1, arena);
        final elem2 = 'remove-elem-2'.toJString();
        final elem2WeakRef = makeWeakRef(elem2, arena);
        final jlist = [elem1, elem2].toJList()..releasedBy(arena);
        elem1.release();
        elem2.release();

        expect(isJavaObjectCollected(elem1WeakRef), isFalse);
        expect(isJavaObjectCollected(elem2WeakRef), isFalse);

        final target = 'remove-elem-2'.toJString()..releasedBy(arena);
        expect(jlist.asDart().remove(target), isTrue);

        expect(
          isJavaObjectCollected(elem2WeakRef),
          isTrue,
          reason: '_JListAdapter.remove leaked removed element global '
              'reference',
        );

        jlist.clear();
        expect(
          isJavaObjectCollected(elem1WeakRef),
          isTrue,
          reason: '_JListAdapter.remove leaked scanned element global '
              'reference',
        );
      });
    });

    testRunner('iterator releases underlying JIterator when exhausted', () {
      using((arena) {
        final elem = 'iter-list-element'.toJString();
        final elemWeakRef = makeWeakRef(elem, arena);
        final jlist = [elem].toJList();
        elem.release();
        final listWeakRef = makeWeakRef(jlist, arena);

        final list = jlist.asDart();
        final it = list.iterator;
        expect(it.moveNext(), isTrue);
        final current = it.current;
        expect(
            current.toDartString(releaseOriginal: true), 'iter-list-element');
        expect(it.moveNext(), isFalse);

        expect(isJavaObjectCollected(listWeakRef), isFalse);
        expect(isJavaObjectCollected(elemWeakRef), isFalse);

        jlist.clear();
        jlist.release();

        expect(
          isJavaObjectCollected(elemWeakRef),
          isTrue,
          reason: 'JIteratorAdapter retained an extra reference to element',
        );
        expect(
          isJavaObjectCollected(listWeakRef),
          isTrue,
          reason: 'JIteratorAdapter leaked underlying JIterator global '
              'reference',
        );
      });
    });

    testRunner('operator [] does not retain extra reference after release', () {
      using((arena) {
        final elem = 'get-list-element'.toJString();
        final elemWeakRef = makeWeakRef(elem, arena);
        final jlist = [elem].toJList()..releasedBy(arena);
        elem.release();

        final fetched = jlist.asDart()[0];
        expect(isJavaObjectCollected(elemWeakRef), isFalse);

        jlist.clear();
        expect(isJavaObjectCollected(elemWeakRef), isFalse);

        fetched.release();
        expect(
          isJavaObjectCollected(elemWeakRef),
          isTrue,
          reason: '_JListAdapter.operator [] retained an extra global '
              'reference',
        );
      });
    });

    testRunner('removeAt does not retain extra reference after release', () {
      using((arena) {
        final elem = 'removeAt-list-element'.toJString();
        final elemWeakRef = makeWeakRef(elem, arena);
        final jlist = [elem].toJList()..releasedBy(arena);
        elem.release();

        final removed = jlist.asDart().removeAt(0);
        expect(isJavaObjectCollected(elemWeakRef), isFalse);

        removed.release();
        expect(
          isJavaObjectCollected(elemWeakRef),
          isTrue,
          reason: '_JListAdapter.removeAt retained an extra global reference',
        );
      });
    });

    testRunner('add does not leak elements', () {
      using((arena) {
        final jlist = <JString>[].toJList()..releasedBy(arena);
        final elem = 'add-list-element'.toJString();
        final elemWeakRef = makeWeakRef(elem, arena);

        jlist.asDart().add(elem);
        elem.release();

        expect(isJavaObjectCollected(elemWeakRef), isFalse);

        jlist.clear();
        expect(
          isJavaObjectCollected(elemWeakRef),
          isTrue,
          reason: '_JListAdapter.add leaked an element global reference',
        );
      });
    });

    testRunner('insert does not leak shifted elements', () {
      using((arena) {
        final elem1 = 'insert-existing-elem'.toJString();
        final elem1WeakRef = makeWeakRef(elem1, arena);
        final elem2 = 'insert-new-elem'.toJString();
        final jlist = [elem1].toJList()..releasedBy(arena);
        elem1.release();

        expect(isJavaObjectCollected(elem1WeakRef), isFalse);

        jlist.asDart().insert(0, elem2);
        elem2.release();

        jlist.clear();
        expect(
          isJavaObjectCollected(elem1WeakRef),
          isTrue,
          reason: '_JListAdapter.insert leaked shifted element global '
              'reference',
        );
      });
    });
  });
}
