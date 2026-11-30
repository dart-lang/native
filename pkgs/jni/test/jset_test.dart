// Copyright (c) 2023, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:collection';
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
  JSet<JString> testDataSet(Arena arena) {
    return {
      '1'.toJString()..releasedBy(arena),
      '2'.toJString()..releasedBy(arena),
      '3'.toJString()..releasedBy(arena),
    }.toJSet()
      ..releasedBy(arena);
  }

  JSet<JString?> testNullableDataSet(Arena arena) {
    return {
      '1'.toJString()..releasedBy(arena),
      '2'.toJString()..releasedBy(arena),
      null,
    }.toJSet()
      ..releasedBy(arena);
  }

  testRunner('length', () {
    using((arena) {
      final set = testDataSet(arena);
      expect(set.size(), 3);
      expect(set.asDart().length, 3);
    });
  });
  testRunner('add', () {
    using((arena) {
      final set = testDataSet(arena).asDart();
      set.add('1'.toJString()..releasedBy(arena));
      expect(set.length, 3);
      set.add('4'.toJString()..releasedBy(arena));
      expect(set.length, 4);
    });
  });
  testRunner('nullable add', () {
    using((arena) {
      final set = testNullableDataSet(arena).asDart();
      set.add('1'.toJString()..releasedBy(arena));
      expect(set.length, 3);
      set.add('4'.toJString()..releasedBy(arena));
      expect(set.length, 4);
      set.add(null);
      expect(set.length, 4);
    });
  });
  testRunner('addAll', () {
    using((arena) {
      final set = testDataSet(arena).asDart();
      final toAdd = testDataSet(arena).asDart();
      toAdd.add('4'.toJString()..releasedBy(arena));
      set.addAll(toAdd);
      expect(set.length, 4);
      set.addAll([
        '1'.toJString()..releasedBy(arena),
        '5'.toJString()..releasedBy(arena),
      ]);
      expect(set.length, 5);
    });
  });
  testRunner('clear, isEmpty, isNotEmpty', () {
    using((arena) {
      final set = testDataSet(arena).asDart();
      set.clear();
      expect(set.isEmpty, true);
      expect(set.isNotEmpty, false);
    });
  });
  testRunner('contains', () {
    using((arena) {
      final set = testDataSet(arena).asDart();
      expect((set as Set<Object?>).contains(1), false);
      expect(set.contains('1'.toJString()..releasedBy(arena)), true);
      expect(set.contains('4'.toJString()..releasedBy(arena)), false);
    });
  });
  testRunner('nullable contains', () {
    using((arena) {
      final set = testNullableDataSet(arena).asDart();
      expect((set as Set<Object?>).contains(1), false);
      expect(set.contains('1'.toJString()..releasedBy(arena)), true);
      expect(set.contains(null), true);
      expect(set.contains('4'.toJString()..releasedBy(arena)), false);
    });
  });
  testRunner('containsAll', () {
    using((arena) {
      final set = testDataSet(arena).asDart();
      expect(set.containsAll(set), true);
      expect(
        set.containsAll([
          '1'.toJString()..releasedBy(arena),
          '2'.toJString()..releasedBy(arena),
        ]),
        true,
      );
      final testSet = testDataSet(arena).asDart();
      testSet.add('4'.toJString()..releasedBy(arena));
      expect(set.containsAll(testSet), false);
      expect(set.containsAll(['4'.toJString()..releasedBy(arena)]), false);
    });
  });
  testRunner('iterator', () {
    using((arena) {
      final set = testDataSet(arena).asDart();
      final it = set.iterator;
      // There are no order guarantees in a hashset.
      final dartSet = <String>{};
      expect(it.moveNext(), true);
      dartSet.add(it.current.toDartString(releaseOriginal: true));
      expect(it.moveNext(), true);
      dartSet.add(it.current.toDartString(releaseOriginal: true));
      expect(it.moveNext(), true);
      dartSet.add(it.current.toDartString(releaseOriginal: true));
      expect(it.moveNext(), false);
      // So we just check if the elements have appeared in some order.
      expect(dartSet, {'1', '2', '3'});
    });
  });
  testRunner('remove', () {
    using((arena) {
      final set = testDataSet(arena).asDart();
      expect((set as Set<Object?>).remove(1), false);
      expect(set.remove('4'.toJString()..releasedBy(arena)), false);
      expect(set.length, 3);
      expect(set.remove('3'.toJString()..releasedBy(arena)), true);
      expect(set.length, 2);
    });
  });
  testRunner('nullable remove', () {
    using((arena) {
      final set = testNullableDataSet(arena).asDart();
      expect((set as Set<Object?>).remove(1), false);
      expect(set.remove('4'.toJString()..releasedBy(arena)), false);
      expect(set.length, 3);
      expect(set.remove(null), true);
      expect(set.length, 2);
    });
  });
  testRunner('removeAll', () {
    using((arena) {
      final set = testDataSet(arena).asDart();
      final toRemoveExclusive = {'4'.toJString()..releasedBy(arena)}.toJSet()
        ..releasedBy(arena);
      set.removeAll(toRemoveExclusive.asDart());
      expect(set.length, 3);
      final toRemoveInclusive = {
        '1'.toJString()..releasedBy(arena),
        '4'.toJString()..releasedBy(arena),
      }.toJSet()
        ..releasedBy(arena);
      set.removeAll(toRemoveInclusive.asDart());
      expect(set.length, 2);
      set.removeAll(['2'.toJString()..releasedBy(arena)]);
      expect(set.length, 1);
    });
  });
  testRunner('retainAll', () {
    using((arena) {
      final set = testDataSet(arena).asDart();
      final toRetain = {
        '1'.toJString()..releasedBy(arena),
        '3'.toJString()..releasedBy(arena),
        '4'.toJString()..releasedBy(arena),
      };
      set.retainAll(set);
      expect(set.length, 3);
      set.retainAll(toRetain);
      expect(set.length, 2);
      final toRetainJSet = toRetain.toJSet()..releasedBy(arena);
      set.retainAll(toRetainJSet.asDart());
      expect(set.length, 2);
    });
  });
  testRunner('==, hashCode', () {
    using((arena) {
      final a = testDataSet(arena).asDart();
      final b = testDataSet(arena).asDart();
      expect(a.hashCode, isNot(b.hashCode));
      expect(a, b);
      expect(a == b, isFalse);
    });
  });
  testRunner('lookup', () {
    using((arena) {
      final set = testDataSet(arena).asDart();
      expect(() => set.lookup('1'.toJString()), throwsUnsupportedError);
    });
  });
  testRunner('toSet', () {
    using((arena) {
      // Test if the set gets copied.
      final set = testDataSet(arena).asDart();
      final setCopy = set.toSet();
      expect(set, setCopy);
      set.add('4'.toJString()..releasedBy(arena));
      expect(set, isNot(setCopy));
    });
  });

  group('global reference leaks', () {
    testRunner('iterator releases underlying JIterator when exhausted', () {
      using((arena) {
        final collectionsClass = JClass.forName('java/util/Collections')
          ..releasedBy(arena);
        final singletonSet = collectionsClass.staticMethodId(
          'singleton',
          '(Ljava/lang/Object;)Ljava/util/Set;',
        );

        final elem = 'singleton-set-element'.toJString();
        final elemWeakRef = makeWeakRef(elem, arena);
        // Collections.singleton(e).iterator() directly captures `e`, so
        // leaking the JIterator keeps `elem` alive even after `jset.release()`.
        final jset = singletonSet(collectionsClass, JSet.type, [elem]);
        elem.release();

        final it = jset.asDart().iterator;
        expect(it.moveNext(), isTrue);
        final current = it.current as JString;
        expect(
          current.toDartString(releaseOriginal: true),
          'singleton-set-element',
        );
        expect(it.moveNext(), isFalse);

        expect(isJavaObjectCollected(elemWeakRef), isFalse);
        jset.release();

        expect(
          isJavaObjectCollected(elemWeakRef),
          isTrue,
          reason: 'JIteratorAdapter leaked underlying JIterator global '
              'reference',
        );
      });
    });

    testRunner('add and remove do not leak elements', () {
      using((arena) {
        final jset = <JString>{}.toJSet()..releasedBy(arena);
        final elem = 'add-remove-set-element'.toJString();
        final elemWeakRef = makeWeakRef(elem, arena);

        final set = jset.asDart();
        expect(set.add(elem), isTrue);
        elem.release();

        expect(isJavaObjectCollected(elemWeakRef), isFalse);

        final target = 'add-remove-set-element'.toJString()..releasedBy(arena);
        expect(set.remove(target), isTrue);

        expect(
          isJavaObjectCollected(elemWeakRef),
          isTrue,
          reason: '_JSetAdapter.add or remove leaked element global reference',
        );
      });
    });

    testRunner('contains does not leak elements', () {
      using((arena) {
        final elem = 'contains-set-element'.toJString();
        final elemWeakRef = makeWeakRef(elem, arena);
        final jset = {elem}.toJSet()..releasedBy(arena);
        elem.release();

        final target = 'contains-set-element'.toJString()..releasedBy(arena);
        expect(jset.asDart().contains(target), isTrue);
        expect(isJavaObjectCollected(elemWeakRef), isFalse);

        jset.clear();
        expect(
          isJavaObjectCollected(elemWeakRef),
          isTrue,
          reason: '_JSetAdapter.contains leaked element global reference',
        );
      });
    });

    testRunner('clear does not leak elements', () {
      using((arena) {
        final elem = 'clear-set-element'.toJString();
        final elemWeakRef = makeWeakRef(elem, arena);
        final jset = {elem}.toJSet()..releasedBy(arena);
        elem.release();

        expect(isJavaObjectCollected(elemWeakRef), isFalse);

        jset.asDart().clear();

        expect(
          isJavaObjectCollected(elemWeakRef),
          isTrue,
          reason: '_JSetAdapter.clear leaked element global reference',
        );
      });
    });

    testRunner('containsAll does not leak elements', () {
      using((arena) {
        final elem1 = 'containsAll-set-elem-1'.toJString();
        final elem1WeakRef = makeWeakRef(elem1, arena);
        final elem2 = 'containsAll-set-elem-2'.toJString();
        final elem2WeakRef = makeWeakRef(elem2, arena);
        final jset = {elem1, elem2}.toJSet()..releasedBy(arena);
        final otherJSet = {elem1}.toJSet()..releasedBy(arena);
        elem1.release();
        elem2.release();

        final dartSet = jset.asDart();
        // _JSetAdapter fast-path.
        expect(dartSet.containsAll(otherJSet.asDart()), isTrue);
        // Dart Iterable path.
        final probe = 'containsAll-set-elem-1'.toJString()..releasedBy(arena);
        expect(dartSet.containsAll([probe]), isTrue);

        jset.clear();
        otherJSet.clear();
        expectCollected(
          [elem1WeakRef, elem2WeakRef],
          reason: '_JSetAdapter.containsAll leaked element global reference',
        );
      });
    });

    testRunner('addAll does not leak elements', () {
      using((arena) {
        final srcJSetElem = 'addAll-src-jset-elem'.toJString();
        final srcJSetElemWeakRef = makeWeakRef(srcJSetElem, arena);
        final srcDartElem = 'addAll-src-dart-elem'.toJString();
        final srcDartElemWeakRef = makeWeakRef(srcDartElem, arena);
        final srcJSet = {srcJSetElem}.toJSet()..releasedBy(arena);
        srcJSetElem.release();
        final dest = <JString>{}.toJSet()..releasedBy(arena);

        final dartDest = dest.asDart();
        // _JSetAdapter fast-path.
        dartDest.addAll(srcJSet.asDart());
        // Dart Iterable path.
        dartDest.addAll([srcDartElem]);
        srcDartElem.release();
        expect(dest.size(), 2);

        dest.clear();
        srcJSet.clear();
        expect(
          isJavaObjectCollected(srcJSetElemWeakRef),
          isTrue,
          reason: '_JSetAdapter.addAll (_JSetAdapter path) leaked element',
        );
        expect(
          isJavaObjectCollected(srcDartElemWeakRef),
          isTrue,
          reason: '_JSetAdapter.addAll (Dart Iterable path) leaked element',
        );
      });
    });

    testRunner('removeAll does not leak elements', () {
      using((arena) {
        final elem1 = 'removeAll-set-elem-1'.toJString();
        final elem1WeakRef = makeWeakRef(elem1, arena);
        final elem2 = 'removeAll-set-elem-2'.toJString();
        final elem2WeakRef = makeWeakRef(elem2, arena);
        final elem3 = 'removeAll-set-elem-3'.toJString();
        final elem3WeakRef = makeWeakRef(elem3, arena);
        final jset = {elem1, elem2, elem3}.toJSet()..releasedBy(arena);
        final toRemoveJSet = {elem1}.toJSet()..releasedBy(arena);
        elem1.release();
        elem2.release();
        elem3.release();

        final dartSet = jset.asDart();
        // _JSetAdapter fast-path.
        dartSet.removeAll(toRemoveJSet.asDart());
        toRemoveJSet.clear();
        expect(
          isJavaObjectCollected(elem1WeakRef),
          isTrue,
          reason: '_JSetAdapter.removeAll (_JSetAdapter path) leaked element',
        );

        // Dart Iterable path.
        final probe2 = 'removeAll-set-elem-2'.toJString()..releasedBy(arena);
        dartSet.removeAll([probe2]);
        expect(
          isJavaObjectCollected(elem2WeakRef),
          isTrue,
          reason: '_JSetAdapter.removeAll (Dart Iterable path) leaked element',
        );

        jset.clear();
        expect(
          isJavaObjectCollected(elem3WeakRef),
          isTrue,
          reason: '_JSetAdapter.removeAll leaked remaining element',
        );
      });
    });

    testRunner('retainAll does not leak elements', () {
      using((arena) {
        final elem1 = 'retainAll-set-elem-1'.toJString();
        final elem1WeakRef = makeWeakRef(elem1, arena);
        final elem2 = 'retainAll-set-elem-2'.toJString();
        final elem2WeakRef = makeWeakRef(elem2, arena);
        final elem3 = 'retainAll-set-elem-3'.toJString();
        final elem3WeakRef = makeWeakRef(elem3, arena);
        final jset = {elem1, elem2, elem3}.toJSet()..releasedBy(arena);
        final keepJSet = {elem1, elem2}.toJSet()..releasedBy(arena);
        elem1.release();
        elem2.release();
        elem3.release();

        final dartSet = jset.asDart();
        // _JSetAdapter fast-path: drops elem3.
        dartSet.retainAll(keepJSet.asDart());
        expect(jset.size(), 2);
        expect(
          isJavaObjectCollected(elem3WeakRef),
          isTrue,
          reason: '_JSetAdapter.retainAll (_JSetAdapter path) leaked dropped '
              'element',
        );

        // Dart Iterable path: drops elem2, keeps elem1.
        final probe1 = 'retainAll-set-elem-1'.toJString()..releasedBy(arena);
        dartSet.retainAll([probe1]);
        keepJSet.clear();
        expect(jset.size(), 1);
        expect(
          isJavaObjectCollected(elem2WeakRef),
          isTrue,
          reason: '_JSetAdapter.retainAll (Dart Iterable path) leaked dropped '
              'element',
        );

        jset.clear();
        expect(
          isJavaObjectCollected(elem1WeakRef),
          isTrue,
          reason: '_JSetAdapter.retainAll (Dart Iterable path) leaked retained '
              'element',
        );
      });
    });

    testRunner('retainAll does not leak when elements.contains throws', () {
      using((arena) {
        final elem1 = 'retainAll-throw-contains-1'.toJString();
        final elem1WeakRef = makeWeakRef(elem1, arena);
        final elem2 = 'retainAll-throw-contains-2'.toJString();
        final elem2WeakRef = makeWeakRef(elem2, arena);
        final elem3 = 'retainAll-throw-contains-3'.toJString();
        final elem3WeakRef = makeWeakRef(elem3, arena);
        final jset = {elem1, elem2, elem3}.toJSet();
        elem1.release();
        elem2.release();
        elem3.release();
        final setWeakRef = makeWeakRef(jset, arena);

        final throwingIterable = _ThrowingContainsIterable(throwAfterCalls: 1);
        expect(
          () => jset.asDart().retainAll(throwingIterable),
          throwsStateError,
        );

        jset.clear();
        jset.release();
        expectCollected(
          [elem1WeakRef, elem2WeakRef, elem3WeakRef],
          reason: '_JSetAdapter.retainAll leaked element when contains threw',
        );
        expectCollected(
          [setWeakRef],
          reason: '_JSetAdapter.retainAll leaked JIterator when contains threw',
        );
      });
    });

    testRunner('retainAll does not leak when JSet.remove throws', () {
      using((arena) {
        final collectionsClass = JClass.forName('java/util/Collections')
          ..releasedBy(arena);
        final unmodifiableSetMethod = collectionsClass.staticMethodId(
          'unmodifiableSet',
          '(Ljava/util/Set;)Ljava/util/Set;',
        );

        final elem1 = 'retainAll-throw-remove-1'.toJString();
        final elem1WeakRef = makeWeakRef(elem1, arena);
        final elem2 = 'retainAll-throw-remove-2'.toJString();
        final elem2WeakRef = makeWeakRef(elem2, arena);
        final backingSet = {elem1, elem2}.toJSet();
        elem1.release();
        elem2.release();
        final unmodifiableSet = unmodifiableSetMethod(
          collectionsClass,
          JSet.type,
          [backingSet],
        );

        var threw = false;
        try {
          unmodifiableSet.asDart().retainAll(const <JObject>[]);
        } on JThrowable catch (e) {
          threw = true;
          e.release();
        }
        expect(threw, isTrue);

        backingSet.clear();
        backingSet.release();
        unmodifiableSet.release();
        expectCollected(
          [elem1WeakRef, elem2WeakRef],
          reason: '_JSetAdapter.retainAll leaked element when remove threw',
        );
      });
    });

    testRunner('intersection does not leak non-matching elements', () {
      using((arena) {
        final elem1 = 'intersection-elem-1'.toJString();
        final elem1WeakRef = makeWeakRef(elem1, arena);
        final elem2 = 'intersection-elem-2'.toJString();
        final elem2WeakRef = makeWeakRef(elem2, arena);
        final jset = {elem1, elem2}.toJSet()..releasedBy(arena);
        elem1.release();
        elem2.release();

        final other = {'intersection-elem-1'.toJString()..releasedBy(arena)};
        final result = jset.asDart().intersection(other);
        expect(result.length, 1);
        for (final e in result) {
          e.release();
        }

        jset.clear();
        expect(
          isJavaObjectCollected(elem1WeakRef),
          isTrue,
          reason: '_JSetAdapter.intersection leaked matched element',
        );
        expect(
          isJavaObjectCollected(elem2WeakRef),
          isTrue,
          reason: '_JSetAdapter.intersection leaked non-matching element',
        );
      });
    });

    testRunner('difference does not leak excluded elements', () {
      using((arena) {
        final elem1 = 'difference-elem-1'.toJString();
        final elem1WeakRef = makeWeakRef(elem1, arena);
        final elem2 = 'difference-elem-2'.toJString();
        final elem2WeakRef = makeWeakRef(elem2, arena);
        final jset = {elem1, elem2}.toJSet()..releasedBy(arena);
        elem1.release();
        elem2.release();

        final other = {'difference-elem-1'.toJString()..releasedBy(arena)};
        final result = jset.asDart().difference(other);
        expect(result.length, 1);
        for (final e in result) {
          e.release();
        }

        jset.clear();
        expect(
          isJavaObjectCollected(elem1WeakRef),
          isTrue,
          reason: '_JSetAdapter.difference leaked excluded element',
        );
        expect(
          isJavaObjectCollected(elem2WeakRef),
          isTrue,
          reason: '_JSetAdapter.difference leaked kept element',
        );
      });
    });

    testRunner('removeWhere does not leak elements', () {
      using((arena) {
        final elem1 = 'removeWhere-set-elem-1'.toJString();
        final elem1WeakRef = makeWeakRef(elem1, arena);
        final elem2 = 'removeWhere-set-elem-2'.toJString();
        final elem2WeakRef = makeWeakRef(elem2, arena);
        final jset = {elem1, elem2}.toJSet()..releasedBy(arena);
        elem1.release();
        elem2.release();

        jset
            .asDart()
            .removeWhere((e) => e.toDartString() == 'removeWhere-set-elem-2');
        expect(jset.size(), 1);
        expect(
          isJavaObjectCollected(elem2WeakRef),
          isTrue,
          reason: '_JSetAdapter.removeWhere leaked removed element',
        );

        jset.clear();
        expect(
          isJavaObjectCollected(elem1WeakRef),
          isTrue,
          reason: '_JSetAdapter.removeWhere leaked retained element',
        );
      });
    });

    testRunner('retainWhere does not leak elements', () {
      using((arena) {
        final elem1 = 'retainWhere-set-elem-1'.toJString();
        final elem1WeakRef = makeWeakRef(elem1, arena);
        final elem2 = 'retainWhere-set-elem-2'.toJString();
        final elem2WeakRef = makeWeakRef(elem2, arena);
        final jset = {elem1, elem2}.toJSet()..releasedBy(arena);
        elem1.release();
        elem2.release();

        jset
            .asDart()
            .retainWhere((e) => e.toDartString() == 'retainWhere-set-elem-1');
        expect(jset.size(), 1);
        expect(
          isJavaObjectCollected(elem2WeakRef),
          isTrue,
          reason: '_JSetAdapter.retainWhere leaked removed element',
        );

        jset.clear();
        expect(
          isJavaObjectCollected(elem1WeakRef),
          isTrue,
          reason: '_JSetAdapter.retainWhere leaked retained element',
        );
      });
    });

    testRunner('toString does not leak elements', () {
      using((arena) {
        final elem = 'toString-set-elem'.toJString();
        final elemWeakRef = makeWeakRef(elem, arena);
        final jset = {elem}.toJSet()..releasedBy(arena);
        elem.release();

        expect(jset.asDart().toString(), '{toString-set-elem}');
        jset.clear();

        expect(
          isJavaObjectCollected(elemWeakRef),
          isTrue,
          reason: '_JSetAdapter.toString leaked element global reference',
        );
      });
    });

    testRunner('addAll with JList adapter does not leak source elements', () {
      using((arena) {
        final elem = 'cross-addAll-list-elem'.toJString();
        final elemWeakRef = makeWeakRef(elem, arena);
        final jlist = [elem].toJList()..releasedBy(arena);
        elem.release();
        final jset = <JString>{}.toJSet()..releasedBy(arena);

        jset.asDart().addAll(jlist.asDart());
        expect(jset.size(), 1);

        jset.clear();
        jlist.clear();
        expect(
          isJavaObjectCollected(elemWeakRef),
          isTrue,
          reason: '_JSetAdapter.addAll leaked elements from _JListAdapter',
        );
      });
    });

    testRunner('removeAll with JList adapter does not leak source elements',
        () {
      using((arena) {
        final elem = 'cross-removeAll-list-elem'.toJString();
        final elemWeakRef = makeWeakRef(elem, arena);
        final jlist = [elem].toJList()..releasedBy(arena);
        final jset = {elem}.toJSet()..releasedBy(arena);
        elem.release();

        jset.asDart().removeAll(jlist.asDart());
        expect(jset.size(), 0);

        jlist.clear();
        expect(
          isJavaObjectCollected(elemWeakRef),
          isTrue,
          reason: '_JSetAdapter.removeAll leaked elements from _JListAdapter',
        );
      });
    });

    testRunner('containsAll with JList adapter does not leak source elements',
        () {
      using((arena) {
        final elem = 'cross-containsAll-list-elem'.toJString();
        final elemWeakRef = makeWeakRef(elem, arena);
        final jlist = [elem].toJList()..releasedBy(arena);
        final jset = {elem}.toJSet()..releasedBy(arena);
        elem.release();

        expect(jset.asDart().containsAll(jlist.asDart()), isTrue);

        jset.clear();
        jlist.clear();
        expect(
          isJavaObjectCollected(elemWeakRef),
          isTrue,
          reason: '_JSetAdapter.containsAll leaked elements from _JListAdapter',
        );
      });
    });

    testRunner('retainAll with JList adapter does not leak source elements',
        () {
      using((arena) {
        final elem1 = 'cross-retainAll-list-elem-1'.toJString();
        final elem1WeakRef = makeWeakRef(elem1, arena);
        final elem2 = 'cross-retainAll-list-elem-2'.toJString();
        final elem2WeakRef = makeWeakRef(elem2, arena);
        final jlist = [elem1].toJList()..releasedBy(arena);
        final jset = {elem1, elem2}.toJSet()..releasedBy(arena);
        elem1.release();
        elem2.release();

        jset.asDart().retainAll(jlist.asDart());
        expect(jset.size(), 1);
        expect(
          isJavaObjectCollected(elem2WeakRef),
          isTrue,
          reason: '_JSetAdapter.retainAll leaked dropped element',
        );

        jset.clear();
        jlist.clear();
        expect(
          isJavaObjectCollected(elem1WeakRef),
          isTrue,
          reason: '_JSetAdapter.retainAll leaked elements from _JListAdapter',
        );
      });
    });

    testRunner('union with JSet adapter does not leak duplicate elements', () {
      using((arena) {
        final shared1 = 'union-shared'.toJString();
        final shared1Weak = makeWeakRef(shared1, arena);
        final shared2 = 'union-shared'.toJString();
        final shared2Weak = makeWeakRef(shared2, arena);
        final onlyA = 'union-only-a'.toJString();
        final onlyAWeak = makeWeakRef(onlyA, arena);
        final onlyB = 'union-only-b'.toJString();
        final onlyBWeak = makeWeakRef(onlyB, arena);

        final jsetA = {shared1, onlyA}.toJSet()..releasedBy(arena);
        final jsetB = {shared2, onlyB}.toJSet()..releasedBy(arena);
        shared1.release();
        shared2.release();
        onlyA.release();
        onlyB.release();

        final result = jsetA.asDart().union(jsetB.asDart());
        final strings = {
          for (final e in result) e.toDartString(releaseOriginal: true),
        };
        expect(strings, {'union-shared', 'union-only-a', 'union-only-b'});

        jsetA.clear();
        jsetB.clear();
        expectCollected([shared1Weak, shared2Weak, onlyAWeak, onlyBWeak]);
      });
    });

    testRunner('intersection does not leak when other.contains throws', () {
      using((arena) {
        final elem1 = 'intersection-throw-1'.toJString();
        final elem1Weak = makeWeakRef(elem1, arena);
        final elem2 = 'intersection-throw-2'.toJString();
        final elem2Weak = makeWeakRef(elem2, arena);
        final jset = {elem1, elem2}.toJSet();
        elem1.release();
        elem2.release();
        final setWeak = makeWeakRef(jset, arena);

        expect(
          () => jset.asDart().intersection(
                _ThrowingContainsSet(throwAfterCalls: 1),
              ),
          throwsStateError,
        );

        jset.clear();
        jset.release();
        expectCollected([elem1Weak, elem2Weak, setWeak]);
      });
    });

    testRunner('join and toString handle null elements without leaking', () {
      using((arena) {
        final elem = 'nullable-set-elem'.toJString();
        final elemWeak = makeWeakRef(elem, arena);
        final jset = <JString?>{elem, null}.toJSet()..releasedBy(arena);
        elem.release();

        final set = jset.asDart();
        final joinedParts = set.join(', ').split(', ').toSet();
        expect(joinedParts, {'nullable-set-elem', 'null'});
        final str = set.toString();
        expect(
          str == '{nullable-set-elem, null}' ||
              str == '{null, nullable-set-elem}',
          isTrue,
        );

        jset.clear();
        expectCollected([elemWeak]);
      });
    });

    testRunner(
        'addAll, containsAll, and removeAll with JArray adapter do not leak',
        () {
      using((arena) {
        final a = 'jarray-set-a'.toJString();
        final b = 'jarray-set-b'.toJString();
        final aWeak = makeWeakRef(a, arena);
        final bWeak = makeWeakRef(b, arena);
        final jarray = JArray.of(JString.type, [a, b])..releasedBy(arena);
        final jset = <JString>{}.toJSet()..releasedBy(arena);
        a.release();
        b.release();

        final set = jset.asDart();
        final arrayView = jarray.asDart();

        set.addAll(arrayView);
        expect(set.length, 2);
        expect(set.containsAll(arrayView), isTrue);

        set.removeAll(arrayView);
        expect(set.isEmpty, isTrue);

        final filler = 'clear'.toJString()..releasedBy(arena);
        jarray[0] = filler;
        jarray[1] = filler;
        expectCollected(
          [aWeak, bWeak],
          reason: '_JSetAdapter bulk methods leaked elements from JArray view',
        );
      });
    });

    testRunner('retainAll with JArray adapter does not leak', () {
      using((arena) {
        final a = 'jarray-retain-a'.toJString();
        final b = 'jarray-retain-b'.toJString();
        final aWeak = makeWeakRef(a, arena);
        final bWeak = makeWeakRef(b, arena);
        final jarray = JArray.of(JString.type, [a])..releasedBy(arena);
        final jset = {a, b}.toJSet()..releasedBy(arena);
        a.release();
        b.release();

        final set = jset.asDart();
        set.retainAll(jarray.asDart());
        expect(set.length, 1);
        expectCollected(
          [bWeak],
          reason: '_JSetAdapter.retainAll with JArray leaked dropped element',
        );

        jset.clear();
        jarray[0] = 'clear'.toJString()..releasedBy(arena);
        expectCollected(
          [aWeak],
          reason: '_JSetAdapter.retainAll with JArray leaked retained element',
        );
      });
    });

    testRunner(
        'union does not release caller-owned elements from other when '
        'iterating other throws', () {
      using((arena) {
        final elem = 'union-owned-elem'.toJString();
        final elemWeak = makeWeakRef(elem, arena);
        final jset = {elem}.toJSet()..releasedBy(arena);
        elem.release();

        final callerObj = 'union-caller-elem'.toJString()..releasedBy(arena);
        expect(
          () => jset.asDart().union(_ThrowingIteratorSet<JString>([callerObj])),
          throwsStateError,
        );

        expect(callerObj.isReleased, isFalse);
        expect(callerObj.toDartString(), 'union-caller-elem');

        jset.clear();
        expectCollected(
          [elemWeak],
          reason: '_JSetAdapter.union leaked copied elements when other threw',
        );
      });
    });

    testRunner('first does not leak JIterator or elements', () {
      using((arena) {
        final elem1 = 'first-set-elem-1'.toJString();
        final elem2 = 'first-set-elem-2'.toJString();
        final elem1Weak = makeWeakRef(elem1, arena);
        final elem2Weak = makeWeakRef(elem2, arena);
        final jset = {elem1, elem2}.toJSet();
        elem1.release();
        elem2.release();
        final setWeak = makeWeakRef(jset, arena);

        final first = jset.asDart().first;
        first.release();
        jset.release();

        expectCollected(
          [setWeak, elem1Weak, elem2Weak],
          reason: '_JSetAdapter.first leaked JIterator or element reference',
        );
      });
    });

    testRunner('last does not leak skipped elements', () {
      using((arena) {
        final elem1 = 'last-set-elem-1'.toJString();
        final elem2 = 'last-set-elem-2'.toJString();
        final elem1Weak = makeWeakRef(elem1, arena);
        final elem2Weak = makeWeakRef(elem2, arena);
        final jset = {elem1, elem2}.toJSet();
        elem1.release();
        elem2.release();
        final setWeak = makeWeakRef(jset, arena);

        final last = jset.asDart().last;
        last.release();
        jset.release();

        expectCollected(
          [setWeak, elem1Weak, elem2Weak],
          reason: '_JSetAdapter.last leaked skipped element reference',
        );
      });
    });

    testRunner('single does not leak JIterator or elements', () {
      using((arena) {
        // SetMixin.single checks length > 1 before iterating, so a 1-element
        // set leaks its unexhausted JIterator; also verify length >= 2.
        final solo = 'single-set-solo'.toJString();
        final soloWeak = makeWeakRef(solo, arena);
        final soloSet = {solo}.toJSet();
        solo.release();
        final soloSetWeak = makeWeakRef(soloSet, arena);

        final returned = soloSet.asDart().single;
        returned.release();
        soloSet.release();

        expectCollected(
          [soloSetWeak, soloWeak],
          reason: '_JSetAdapter.single leaked JIterator on 1-element set',
        );

        final elem1 = 'single-set-elem-1'.toJString();
        final elem2 = 'single-set-elem-2'.toJString();
        final elem1Weak = makeWeakRef(elem1, arena);
        final elem2Weak = makeWeakRef(elem2, arena);
        final jset = {elem1, elem2}.toJSet();
        elem1.release();
        elem2.release();
        final setWeak = makeWeakRef(jset, arena);

        expect(() => jset.asDart().single, throwsStateError);
        jset.release();

        expectCollected(
          [setWeak, elem1Weak, elem2Weak],
          reason: '_JSetAdapter.single leaked element or JIterator on error',
        );
      });
    });

    testRunner('elementAt does not leak skipped elements or JIterator', () {
      using((arena) {
        final elem1 = 'elemAt-set-elem-1'.toJString();
        final elem2 = 'elemAt-set-elem-2'.toJString();
        final elem1Weak = makeWeakRef(elem1, arena);
        final elem2Weak = makeWeakRef(elem2, arena);
        final jset = {elem1, elem2}.toJSet();
        elem1.release();
        elem2.release();
        final setWeak = makeWeakRef(jset, arena);

        final second = jset.asDart().elementAt(1);
        second.release();
        jset.release();

        expectCollected(
          [setWeak, elem1Weak, elem2Weak],
          reason: '_JSetAdapter.elementAt leaked skipped element or JIterator',
        );
      });
    });

    testRunner(
        'removeWhere releases non-matching elements immediately during '
        'iteration', () {
      using((arena) {
        final elem1 = 'rw-spike-1'.toJString()..releasedBy(arena);
        final elem2 = 'rw-spike-2'.toJString()..releasedBy(arena);
        final jset = {elem1, elem2}.toJSet()..releasedBy(arena);

        JString? firstArg;
        var secondSawFirstReleased = false;
        jset.asDart().removeWhere((e) {
          if (firstArg == null) {
            firstArg = e;
          } else {
            secondSawFirstReleased = firstArg!.isReleased;
          }
          return false;
        });
        expect(
          secondSawFirstReleased,
          isTrue,
          reason: '_JSetAdapter.removeWhere kept non-matching element alive '
              'across iterations',
        );
      });
    });
  });
}

final class _ThrowingIteratorSet<E> with SetBase<E> {
  final List<E> _prefix;

  _ThrowingIteratorSet([this._prefix = const []]);

  @override
  bool add(E value) => false;

  @override
  bool contains(Object? element) => false;

  @override
  Iterator<E> get iterator => (() sync* {
        yield* _prefix;
        throw StateError('iterator failed');
      })()
          .iterator;

  @override
  int get length => _prefix.length + 1;

  @override
  E? lookup(Object? element) => null;

  @override
  bool remove(Object? value) => false;

  @override
  Set<E> toSet() => {};
}

final class _ThrowingContainsSet with SetBase<Object?> {
  final int throwAfterCalls;
  var _calls = 0;

  _ThrowingContainsSet({required this.throwAfterCalls});

  @override
  bool add(Object? value) => false;

  @override
  bool contains(Object? element) {
    if (_calls >= throwAfterCalls) {
      throw StateError('contains failed');
    }
    _calls++;
    return true;
  }

  @override
  Iterator<Object?> get iterator => const <Object?>[].iterator;

  @override
  int get length => 0;

  @override
  Object? lookup(Object? element) => null;

  @override
  bool remove(Object? value) => false;

  @override
  Set<Object?> toSet() => {};
}

final class _ThrowingContainsIterable with Iterable<Object?> {
  final int throwAfterCalls;
  var _calls = 0;

  _ThrowingContainsIterable({required this.throwAfterCalls});

  @override
  bool contains(Object? element) {
    if (_calls >= throwAfterCalls) {
      throw StateError('contains failed');
    }
    _calls++;
    return false;
  }

  @override
  Iterator<Object?> get iterator => const <Object?>[].iterator;
}
