// Copyright (c) 2023, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';
import 'dart:math';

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
      expect((list as List<Object>).remove(1), false);
    });
  });
  testRunner('nullable remove', () {
    using((arena) {
      final list = testNullableDataList(arena).asDart();
      expect(list.remove('3'.toJString()..releasedBy(arena)), false);
      expect(list.length, 3);
      expect(list.remove(null), true);
      expect(list.length, 2);
      expect((list as List<Object?>).remove(1), false);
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

    testRunner('contains does not leak elements', () {
      using((arena) {
        final elem1 = 'contains-list-elem-1'.toJString();
        final elem1WeakRef = makeWeakRef(elem1, arena);
        final elem2 = 'contains-list-elem-2'.toJString();
        final elem2WeakRef = makeWeakRef(elem2, arena);
        final jlist = [elem1, elem2].toJList()..releasedBy(arena);
        elem1.release();
        elem2.release();

        final list = jlist.asDart();
        final target = 'contains-list-elem-2'.toJString()..releasedBy(arena);
        final missing = 'contains-list-missing'.toJString()..releasedBy(arena);
        expect(list.contains(target), isTrue);
        expect(list.contains(missing), isFalse);
        expect((list as List<Object>).contains(123), isFalse);

        jlist.clear();
        expectCollected(
          [elem1WeakRef, elem2WeakRef],
          reason: '_JListAdapter.contains leaked element global reference',
        );
      });
    });

    testRunner('indexOf does not leak elements or subList', () {
      using((arena) {
        final elem1 = 'indexOf-list-elem-1'.toJString();
        final elem1WeakRef = makeWeakRef(elem1, arena);
        final elem2 = 'indexOf-list-elem-2'.toJString();
        final elem2WeakRef = makeWeakRef(elem2, arena);
        final elem3 = 'indexOf-list-elem-3'.toJString();
        final elem3WeakRef = makeWeakRef(elem3, arena);
        final jlist = [elem1, elem2, elem3].toJList();
        elem1.release();
        elem2.release();
        elem3.release();
        final listWeakRef = makeWeakRef(jlist, arena);

        final list = jlist.asDart();
        final t1 = 'indexOf-list-elem-1'.toJString()..releasedBy(arena);
        final t3 = 'indexOf-list-elem-3'.toJString()..releasedBy(arena);
        expect(list.indexOf(t3), 2);
        expect(list.indexOf(t3, 1), 2);
        expect(list.indexOf(t1, 1), -1);
        expect(list.indexOf(t1, 3), -1);
        expect((list as List<Object>).indexOf(123), -1);

        jlist.clear();
        jlist.release();
        expectCollected(
          [elem1WeakRef, elem2WeakRef, elem3WeakRef],
          reason: '_JListAdapter.indexOf leaked element global reference',
        );
        expectCollected(
          [listWeakRef],
          reason: '_JListAdapter.indexOf leaked subList global reference',
        );
      });
    });

    testRunner('lastIndexOf does not leak elements or subList', () {
      using((arena) {
        final elem1 = 'lastIndexOf-list-elem-1'.toJString();
        final elem1WeakRef = makeWeakRef(elem1, arena);
        final elem2 = 'lastIndexOf-list-elem-2'.toJString();
        final elem2WeakRef = makeWeakRef(elem2, arena);
        final elem3 = 'lastIndexOf-list-elem-3'.toJString();
        final elem3WeakRef = makeWeakRef(elem3, arena);
        final jlist = [elem1, elem2, elem3].toJList();
        elem1.release();
        elem2.release();
        elem3.release();
        final listWeakRef = makeWeakRef(jlist, arena);

        final list = jlist.asDart();
        final t2 = 'lastIndexOf-list-elem-2'.toJString()..releasedBy(arena);
        final t3 = 'lastIndexOf-list-elem-3'.toJString()..releasedBy(arena);
        expect(list.lastIndexOf(t3), 2);
        expect(list.lastIndexOf(t2, 1), 1);
        expect(list.lastIndexOf(t3, 1), -1);
        expect(list.lastIndexOf(t2, -1), -1);
        expect((list as List<Object>).lastIndexOf(123), -1);

        jlist.clear();
        jlist.release();
        expectCollected(
          [elem1WeakRef, elem2WeakRef, elem3WeakRef],
          reason: '_JListAdapter.lastIndexOf leaked element global reference',
        );
        expectCollected(
          [listWeakRef],
          reason: '_JListAdapter.lastIndexOf leaked subList global reference',
        );
      });
    });

    testRunner('insertAll does not leak elements', () {
      using((arena) {
        final elem1 = 'insertAll-dest-elem'.toJString();
        final elem1WeakRef = makeWeakRef(elem1, arena);
        final srcElem1 = 'insertAll-src-jlist-elem'.toJString();
        final srcElem1WeakRef = makeWeakRef(srcElem1, arena);
        final srcElem2 = 'insertAll-src-dart-elem'.toJString();
        final srcElem2WeakRef = makeWeakRef(srcElem2, arena);

        final dest = [elem1].toJList()..releasedBy(arena);
        final src = [srcElem1].toJList()..releasedBy(arena);
        elem1.release();
        srcElem1.release();

        final dartDest = dest.asDart();
        dartDest.insertAll(0, src.asDart());
        dartDest.insertAll(1, [srcElem2]);
        srcElem2.release();
        expect(dartDest.length, 3);

        dest.clear();
        src.clear();
        expect(
          isJavaObjectCollected(elem1WeakRef),
          isTrue,
          reason: '_JListAdapter.insertAll leaked shifted element',
        );
        expect(
          isJavaObjectCollected(srcElem1WeakRef),
          isTrue,
          reason: '_JListAdapter.insertAll (_JListAdapter path) leaked element',
        );
        expect(
          isJavaObjectCollected(srcElem2WeakRef),
          isTrue,
          reason: '_JListAdapter.insertAll (Dart Iterable path) leaked element',
        );
      });
    });

    testRunner('addAll (_JListAdapter fast-path) does not leak elements', () {
      using((arena) {
        final elem1 = 'addAll-dest-elem'.toJString();
        final elem1WeakRef = makeWeakRef(elem1, arena);
        final srcElem = 'addAll-src-jlist-elem'.toJString();
        final srcElemWeakRef = makeWeakRef(srcElem, arena);

        final dest = [elem1].toJList()..releasedBy(arena);
        final src = [srcElem].toJList()..releasedBy(arena);
        elem1.release();
        srcElem.release();

        dest.asDart().addAll(src.asDart());
        expect(dest.size(), 2);

        dest.clear();
        src.clear();
        expect(
          isJavaObjectCollected(elem1WeakRef),
          isTrue,
          reason: '_JListAdapter.addAll leaked destination element',
        );
        expect(
          isJavaObjectCollected(srcElemWeakRef),
          isTrue,
          reason: '_JListAdapter.addAll (_JListAdapter path) leaked source '
              'element',
        );
      });
    });

    testRunner('removeRange does not leak removed elements or subList', () {
      using((arena) {
        final elem1 = 'removeRange-elem-1'.toJString();
        final elem1WeakRef = makeWeakRef(elem1, arena);
        final elem2 = 'removeRange-elem-2'.toJString();
        final elem2WeakRef = makeWeakRef(elem2, arena);
        final elem3 = 'removeRange-elem-3'.toJString();
        final elem3WeakRef = makeWeakRef(elem3, arena);
        final jlist = [elem1, elem2, elem3].toJList();
        elem1.release();
        elem2.release();
        elem3.release();
        final listWeakRef = makeWeakRef(jlist, arena);

        jlist.asDart().removeRange(0, 2);
        expect(jlist.size(), 1);

        expect(
          isJavaObjectCollected(elem1WeakRef),
          isTrue,
          reason: '_JListAdapter.removeRange leaked removed element',
        );
        expect(
          isJavaObjectCollected(elem2WeakRef),
          isTrue,
          reason: '_JListAdapter.removeRange leaked removed element',
        );
        expect(isJavaObjectCollected(elem3WeakRef), isFalse);

        jlist.clear();
        jlist.release();
        expect(
          isJavaObjectCollected(elem3WeakRef),
          isTrue,
          reason: '_JListAdapter.removeRange leaked remaining element',
        );
        expect(
          isJavaObjectCollected(listWeakRef),
          isTrue,
          reason: '_JListAdapter.removeRange leaked subList global reference',
        );
      });
    });

    testRunner('replaceRange does not leak shifted or replaced elements', () {
      using((arena) {
        final elem1 = 'replaceRange-elem-1'.toJString();
        final elem1WeakRef = makeWeakRef(elem1, arena);
        final elem2 = 'replaceRange-elem-2'.toJString();
        final elem2WeakRef = makeWeakRef(elem2, arena);
        final replacement1 = 'replaceRange-new-1'.toJString();
        final replacement2 = 'replaceRange-new-2'.toJString();
        final jlist = [elem1, elem2].toJList()..releasedBy(arena);
        elem1.release();
        elem2.release();

        // Grow range so elem2 is shifted via operator [].
        final dartList = jlist.asDart();
        dartList.replaceRange(0, 1, [replacement1, replacement2]);
        replacement1.release();
        replacement2.release();
        expect(
          dartList.join(', '),
          'replaceRange-new-1, replaceRange-new-2, replaceRange-elem-2',
        );

        expect(
          isJavaObjectCollected(elem1WeakRef),
          isTrue,
          reason: '_JListAdapter.replaceRange leaked replaced element',
        );

        jlist.clear();
        expect(
          isJavaObjectCollected(elem2WeakRef),
          isTrue,
          reason: '_JListAdapter.replaceRange leaked shifted element',
        );
      });
    });

    testRunner(
        'replaceRange with this, aliased view, and JCollectionAdapter works '
        'without leaks', () {
      using((arena) {
        final a = 'rr-a'.toJString();
        final b = 'rr-b'.toJString();
        final c = 'rr-c'.toJString();
        final aWeak = makeWeakRef(a, arena);
        final bWeak = makeWeakRef(b, arena);
        final cWeak = makeWeakRef(c, arena);
        final jlist = [a, b, c].toJList()..releasedBy(arena);
        a.release();
        b.release();
        c.release();

        // Self replacement via identical adapter.
        final list = jlist.asDart();
        list.replaceRange(1, 2, list);
        expect(list.join(', '), 'rr-a, rr-a, rr-b, rr-c, rr-c');

        // Aliased view replacement via separate jlist.asDart().
        final alias = jlist.asDart();
        list.replaceRange(0, 4, alias);
        expect(list.join(', '), 'rr-a, rr-a, rr-b, rr-c, rr-c, rr-c');

        // Cross-collection replacement via JSet adapter.
        final d = 'rr-d'.toJString();
        final dWeak = makeWeakRef(d, arena);
        final jset = {d}.toJSet()..releasedBy(arena);
        d.release();
        list.replaceRange(1, 5, jset.asDart());
        expect(list.join(', '), 'rr-a, rr-d, rr-c');

        jlist.clear();
        jset.clear();
        expectCollected([aWeak, bWeak, cWeak, dWeak]);
      });
    });

    testRunner('shuffle does not leak elements', () {
      using((arena) {
        final elem1 = 'shuffle-elem-1'.toJString();
        final elem1WeakRef = makeWeakRef(elem1, arena);
        final elem2 = 'shuffle-elem-2'.toJString();
        final elem2WeakRef = makeWeakRef(elem2, arena);
        final elem3 = 'shuffle-elem-3'.toJString();
        final elem3WeakRef = makeWeakRef(elem3, arena);
        final jlist = [elem1, elem2, elem3].toJList()..releasedBy(arena);
        elem1.release();
        elem2.release();
        elem3.release();

        final dartList = jlist.asDart();
        dartList.shuffle(Random(0));
        expect(
          dartList.join(',').split(',').toSet(),
          {'shuffle-elem-1', 'shuffle-elem-2', 'shuffle-elem-3'},
        );
        jlist.clear();

        expectCollected(
          [elem1WeakRef, elem2WeakRef, elem3WeakRef],
          reason: '_JListAdapter.shuffle leaked element global reference',
        );
      });
    });

    testRunner('sort does not leak elements', () {
      using((arena) {
        final elem1 = 'sort-elem-b'.toJString();
        final elem1WeakRef = makeWeakRef(elem1, arena);
        final elem2 = 'sort-elem-a'.toJString();
        final elem2WeakRef = makeWeakRef(elem2, arena);
        final jlist = [elem1, elem2].toJList()..releasedBy(arena);
        elem1.release();
        elem2.release();

        final dartList = jlist.asDart();
        dartList.sort(
          (a, b) => a.toDartString().compareTo(b.toDartString()),
        );
        expect(dartList.join(', '), 'sort-elem-a, sort-elem-b');
        jlist.clear();

        expectCollected(
          [elem1WeakRef, elem2WeakRef],
          reason: '_JListAdapter.sort leaked element global reference',
        );
      });
    });

    testRunner('sort does not leak when compare throws', () {
      using((arena) {
        final elem1 = 'sort-throw-1'.toJString();
        final elem1WeakRef = makeWeakRef(elem1, arena);
        final elem2 = 'sort-throw-2'.toJString();
        final elem2WeakRef = makeWeakRef(elem2, arena);
        final jlist = [elem1, elem2].toJList()..releasedBy(arena);
        elem1.release();
        elem2.release();

        expect(
          () => jlist.asDart().sort((a, b) => throw StateError('compare fail')),
          throwsStateError,
        );
        jlist.clear();

        expectCollected([elem1WeakRef, elem2WeakRef]);
      });
    });

    testRunner('removeWhere does not leak when test throws', () {
      using((arena) {
        final elem1 = 'removeWhere-throw-1'.toJString();
        final elem1WeakRef = makeWeakRef(elem1, arena);
        final elem2 = 'removeWhere-throw-2'.toJString();
        final elem2WeakRef = makeWeakRef(elem2, arena);
        final jlist = [elem1, elem2].toJList()..releasedBy(arena);
        elem1.release();
        elem2.release();

        var calls = 0;
        expect(
          () => jlist.asDart().removeWhere((e) {
            if (calls++ == 1) throw StateError('test fail');
            return false;
          }),
          throwsStateError,
        );
        jlist.clear();

        expectCollected([elem1WeakRef, elem2WeakRef]);
      });
    });

    testRunner('setRange and setAll do not leak and handle overlapping ranges',
        () {
      using((arena) {
        final a = 'sr-a'.toJString();
        final b = 'sr-b'.toJString();
        final c = 'sr-c'.toJString();
        final d = 'sr-d'.toJString();
        final aWeak = makeWeakRef(a, arena);
        final bWeak = makeWeakRef(b, arena);
        final cWeak = makeWeakRef(c, arena);
        final dWeak = makeWeakRef(d, arena);
        final jlist = [a, b, c, d].toJList()..releasedBy(arena);
        a.release();
        b.release();
        c.release();
        d.release();

        final list = jlist.asDart();
        // Overlapping right shift on self.
        list.setRange(1, 4, list, 0);
        expect(list.join(', '), 'sr-a, sr-a, sr-b, sr-c');
        expect(isJavaObjectCollected(dWeak), isTrue);

        // Overlapping left shift via aliased view.
        list.setRange(0, 3, jlist.asDart(), 1);
        expect(list.join(', '), 'sr-a, sr-b, sr-c, sr-c');

        // Copy from JArray view and JSet adapter.
        final x = 'sr-x'.toJString();
        final y = 'sr-y'.toJString();
        final xWeak = makeWeakRef(x, arena);
        final yWeak = makeWeakRef(y, arena);
        final jarray = JArray.of(JString.type, [x, y])..releasedBy(arena);
        final jset = {y}.toJSet()..releasedBy(arena);
        x.release();
        y.release();

        list.setRange(0, 2, jarray.asDart());
        expect(list.join(', '), 'sr-x, sr-y, sr-c, sr-c');

        list.setAll(2, jarray.asDart());
        expect(list.join(', '), 'sr-x, sr-y, sr-x, sr-y');

        list.setAll(0, jset.asDart());
        expect(list.join(', '), 'sr-y, sr-y, sr-x, sr-y');

        list.setAll(0, list);
        expect(list.join(', '), 'sr-y, sr-y, sr-x, sr-y');

        jlist.clear();
        jset.clear();
        jarray[0] = 'clear'.toJString()..releasedBy(arena);
        jarray[1] = 'clear'.toJString()..releasedBy(arena);
        expectCollected([aWeak, bWeak, cWeak, xWeak, yWeak]);
      });
    });

    testRunner('join and toString handle null elements without leaking', () {
      using((arena) {
        final elem = 'nullable-list-elem'.toJString();
        final elemWeakRef = makeWeakRef(elem, arena);
        final jlist = <JString?>[elem, null].toJList()..releasedBy(arena);
        elem.release();

        final list = jlist.asDart();
        expect(list.join(', '), 'nullable-list-elem, null');
        expect(list.toString(), '[nullable-list-elem, null]');

        jlist.clear();
        expectCollected([elemWeakRef]);
      });
    });

    testRunner('removeWhere does not leak elements', () {
      using((arena) {
        final elem1 = 'removeWhere-elem-1'.toJString();
        final elem1WeakRef = makeWeakRef(elem1, arena);
        final elem2 = 'removeWhere-elem-2'.toJString();
        final elem2WeakRef = makeWeakRef(elem2, arena);
        final jlist = [elem1, elem2].toJList()..releasedBy(arena);
        elem1.release();
        elem2.release();

        jlist
            .asDart()
            .removeWhere((e) => e.toDartString() == 'removeWhere-elem-2');
        expect(jlist.size(), 1);
        expectCollected(
          [elem2WeakRef],
          reason: '_JListAdapter.removeWhere leaked removed element',
        );

        jlist.clear();
        expectCollected(
          [elem1WeakRef],
          reason: '_JListAdapter.removeWhere leaked retained element',
        );
      });
    });

    testRunner('retainWhere does not leak elements', () {
      using((arena) {
        final elem1 = 'retainWhere-elem-1'.toJString();
        final elem1WeakRef = makeWeakRef(elem1, arena);
        final elem2 = 'retainWhere-elem-2'.toJString();
        final elem2WeakRef = makeWeakRef(elem2, arena);
        final jlist = [elem1, elem2].toJList()..releasedBy(arena);
        elem1.release();
        elem2.release();

        jlist
            .asDart()
            .retainWhere((e) => e.toDartString() == 'retainWhere-elem-1');
        expect(jlist.size(), 1);
        expectCollected(
          [elem2WeakRef],
          reason: '_JListAdapter.retainWhere leaked removed element',
        );

        jlist.clear();
        expectCollected(
          [elem1WeakRef],
          reason: '_JListAdapter.retainWhere leaked retained element',
        );
      });
    });

    testRunner('join does not leak elements', () {
      using((arena) {
        final elem1 = 'join-list-elem-1'.toJString();
        final elem1WeakRef = makeWeakRef(elem1, arena);
        final elem2 = 'join-list-elem-2'.toJString();
        final elem2WeakRef = makeWeakRef(elem2, arena);
        final jlist = [elem1, elem2].toJList()..releasedBy(arena);
        elem1.release();
        elem2.release();

        expect(
          jlist.asDart().join(', '),
          'join-list-elem-1, join-list-elem-2',
        );
        jlist.clear();

        expectCollected(
          [elem1WeakRef, elem2WeakRef],
          reason: '_JListAdapter.join leaked element global reference',
        );
      });
    });

    testRunner('toString does not leak elements', () {
      using((arena) {
        final elem1 = 'toString-list-elem-1'.toJString();
        final elem1WeakRef = makeWeakRef(elem1, arena);
        final jlist = [elem1].toJList()..releasedBy(arena);
        elem1.release();

        expect(jlist.asDart().toString(), '[toString-list-elem-1]');
        jlist.clear();

        expectCollected(
          [elem1WeakRef],
          reason: '_JListAdapter.toString leaked element global reference',
        );
      });
    });

    testRunner('addAll with JSet adapter does not leak source elements', () {
      using((arena) {
        final elem = 'cross-addAll-set-elem'.toJString();
        final elemWeakRef = makeWeakRef(elem, arena);
        final jset = {elem}.toJSet()..releasedBy(arena);
        elem.release();
        final jlist = <JString>[].toJList()..releasedBy(arena);

        jlist.asDart().addAll(jset.asDart());
        expect(jlist.size(), 1);

        jlist.clear();
        jset.clear();
        expectCollected(
          [elemWeakRef],
          reason: '_JListAdapter.addAll leaked elements from _JSetAdapter',
        );
      });
    });

    testRunner('insertAll with JSet adapter does not leak source elements', () {
      using((arena) {
        final elem = 'cross-insertAll-set-elem'.toJString();
        final elemWeakRef = makeWeakRef(elem, arena);
        final jset = {elem}.toJSet()..releasedBy(arena);
        elem.release();
        final jlist = <JString>[].toJList()..releasedBy(arena);

        jlist.asDart().insertAll(0, jset.asDart());
        expect(jlist.size(), 1);

        jlist.clear();
        jset.clear();
        expectCollected(
          [elemWeakRef],
          reason: '_JListAdapter.insertAll leaked elements from _JSetAdapter',
        );
      });
    });

    testRunner(
        'addAll, insertAll, and replaceRange with JArray adapter do not leak',
        () {
      using((arena) {
        final a = 'jarray-list-a'.toJString();
        final b = 'jarray-list-b'.toJString();
        final c = 'jarray-list-c'.toJString();
        final aWeak = makeWeakRef(a, arena);
        final bWeak = makeWeakRef(b, arena);
        final cWeak = makeWeakRef(c, arena);
        final jarray = JArray.of(JString.type, [a, b])..releasedBy(arena);
        final jlist = [c].toJList()..releasedBy(arena);
        a.release();
        b.release();
        c.release();

        final list = jlist.asDart();
        final arrayView = jarray.asDart();

        list.addAll(arrayView);
        expect(list.join(', '), 'jarray-list-c, jarray-list-a, jarray-list-b');

        list.insertAll(1, arrayView);
        expect(
          list.join(', '),
          'jarray-list-c, jarray-list-a, jarray-list-b, '
          'jarray-list-a, jarray-list-b',
        );

        list.replaceRange(0, 3, arrayView);
        expect(
          list.join(', '),
          'jarray-list-a, jarray-list-b, jarray-list-a, jarray-list-b',
        );
        expectCollected([cWeak]);

        jlist.clear();
        final filler = 'clear'.toJString()..releasedBy(arena);
        jarray[0] = filler;
        jarray[1] = filler;
        expectCollected(
          [aWeak, bWeak],
          reason: '_JListAdapter bulk methods leaked elements from JArray view',
        );
      });
    });

    testRunner(
        'setAll with JSet adapter throws RangeError without partial mutation '
        'when out of bounds', () {
      using((arena) {
        final a = 'setAll-oob-a'.toJString();
        final b = 'setAll-oob-b'.toJString();
        final x = 'setAll-oob-x'.toJString();
        final y = 'setAll-oob-y'.toJString();
        final jlist = [a, b].toJList()..releasedBy(arena);
        final jset = {x, y}.toJSet()..releasedBy(arena);
        a.release();
        b.release();
        x.release();
        y.release();

        final list = jlist.asDart();
        expect(
          () => list.setAll(1, jset.asDart()),
          throwsRangeError,
        );
        expect(list.join(', '), 'setAll-oob-a, setAll-oob-b');
      });
    });

    testRunner(
        'setRange with non-List JCollectionAdapter (JSet, JMap.keys, '
        'JMap.values) works without leaks and throws StateError when short',
        () {
      using((arena) {
        final d1 = 'sr-nl-d1'.toJString();
        final d2 = 'sr-nl-d2'.toJString();
        final d3 = 'sr-nl-d3'.toJString();
        final s1 = 'sr-nl-s1'.toJString();
        final s2 = 'sr-nl-s2'.toJString();
        final k1 = 'sr-nl-k1'.toJString();
        final k2 = 'sr-nl-k2'.toJString();
        final v1 = 'sr-nl-v1'.toJString();
        final v2 = 'sr-nl-v2'.toJString();
        final weaks = [
          for (final obj in [d1, d2, d3, s1, s2, k1, k2, v1, v2])
            makeWeakRef(obj, arena),
        ];

        final jlist = [d1, d2, d3].toJList()..releasedBy(arena);
        final jset = {s1, s2}.toJSet()..releasedBy(arena);
        final jmap = {k1: v1, k2: v2}.toJMap()..releasedBy(arena);
        for (final obj in [d1, d2, d3, s1, s2, k1, k2, v1, v2]) {
          obj.release();
        }

        final list = jlist.asDart();
        list.setRange(0, 1, jset.asDart(), 1);
        final fromSet = list[0].toDartString(releaseOriginal: true);
        expect(fromSet, anyOf('sr-nl-s1', 'sr-nl-s2'));

        list.setRange(1, 3, jmap.asDart().keys);
        expect(
          {
            list[1].toDartString(releaseOriginal: true),
            list[2].toDartString(releaseOriginal: true),
          },
          {'sr-nl-k1', 'sr-nl-k2'},
        );

        list.setRange(0, 2, jmap.asDart().values);
        expect(
          {
            list[0].toDartString(releaseOriginal: true),
            list[1].toDartString(releaseOriginal: true),
          },
          {'sr-nl-v1', 'sr-nl-v2'},
        );

        expect(() => list.setRange(0, 3, jset.asDart()), throwsStateError);
        expect(() => list.setRange(0, 1, jset.asDart(), 3), throwsStateError);

        jlist.clear();
        jset.clear();
        jmap.clear();
        expectCollected(
          weaks,
          reason: 'copyJIterableRange non-List path leaked element references',
        );
      });
    });

    testRunner('insertAll with lazy self-view inserts filtered elements', () {
      using((arena) {
        final a = 'self-ins-a'.toJString();
        final b = 'self-ins-b'.toJString();
        final c = 'self-ins-c'.toJString();
        final jlist = [a, b, c].toJList()..releasedBy(arena);
        a.release();
        b.release();
        c.release();

        final list = jlist.asDart();
        list.insertAll(
          0,
          list.where((e) {
            e.releasedBy(arena);
            return e.toDartString() == 'self-ins-b';
          }),
        );
        expect(
          list.join(', '),
          'self-ins-b, self-ins-a, self-ins-b, self-ins-c',
        );
      });
    });

    testRunner('replaceRange with lazy self-view replaces elements cleanly',
        () {
      using((arena) {
        final a = 'self-rr-a'.toJString();
        final b = 'self-rr-b'.toJString();
        final c = 'self-rr-c'.toJString();
        final jlist = [a, b, c].toJList()..releasedBy(arena);
        a.release();
        b.release();
        c.release();

        final list = jlist.asDart();
        list.replaceRange(
          0,
          1,
          list.where((e) {
            e.releasedBy(arena);
            return e.toDartString() != 'self-rr-a';
          }),
        );
        expect(
          list.join(', '),
          'self-rr-b, self-rr-c, self-rr-b, self-rr-c',
        );
      });
    });

    testRunner('toSet does not leak duplicate elements', () {
      using((arena) {
        final elem1 = 'dup-list-elem'.toJString();
        final elem2 = 'dup-list-elem'.toJString();
        final elem1Weak = makeWeakRef(elem1, arena);
        final elem2Weak = makeWeakRef(elem2, arena);
        final jlist = [elem1, elem2].toJList()..releasedBy(arena);
        elem1.release();
        elem2.release();

        final set = jlist.asDart().toSet();
        expect(set.length, 1);
        for (final e in set) {
          e.release();
        }

        jlist.clear();
        expectCollected(
          [elem1Weak, elem2Weak],
          reason: '_JListAdapter.toSet leaked duplicate element global '
              'reference',
        );
      });
    });

    testRunner(
        'removeWhere throws ConcurrentModificationError on concurrent '
        'modification', () {
      using((arena) {
        final a = 'cm-rw-a'.toJString()..releasedBy(arena);
        final b = 'cm-rw-b'.toJString()..releasedBy(arena);
        final extra = 'cm-rw-extra'.toJString()..releasedBy(arena);
        final jlist = [a, b].toJList()..releasedBy(arena);

        final list = jlist.asDart();
        var first = true;
        expect(
          () => list.removeWhere((e) {
            if (first) {
              first = false;
              list.add(extra);
            }
            return false;
          }),
          throwsConcurrentModificationError,
        );
      });
    });

    testRunner(
        'retainWhere throws ConcurrentModificationError on concurrent '
        'modification', () {
      using((arena) {
        final a = 'cm-ret-a'.toJString()..releasedBy(arena);
        final b = 'cm-ret-b'.toJString()..releasedBy(arena);
        final extra = 'cm-ret-extra'.toJString()..releasedBy(arena);
        final jlist = [a, b].toJList()..releasedBy(arena);

        final list = jlist.asDart();
        var first = true;
        expect(
          () => list.retainWhere((e) {
            if (first) {
              first = false;
              list.add(extra);
              return false;
            }
            return true;
          }),
          throwsConcurrentModificationError,
        );
      });
    });
  });
}
