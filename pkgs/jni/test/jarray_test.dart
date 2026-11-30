// Copyright (c) 2022, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:ffi';
import 'dart:io';
import 'dart:math';

import 'package:jni/jni.dart';
import 'package:jni/src/third_party/generated_bindings.dart';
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
  testRunner('Java boolean array', () {
    using((arena) {
      final array = JBooleanArray(3)..releasedBy(arena);
      var counter = 0;
      for (final element in array.asDart()) {
        expect(element, array[counter]);
        ++counter;
      }
      expect(counter, array.length);
      expect(array.length, 3);
      array[0] = true;
      array[1] = false;
      array[2] = false;
      expect(array[0], true);
      expect(array[1], false);
      expect(array[2], false);
      final firstTwo = array.getRange(0, 2);
      expect(firstTwo.length, 2);
      expect(firstTwo.elementSizeInBytes, sizeOf<JBooleanMarker>());
      expect(firstTwo[0], 1);
      expect(firstTwo[1], 0);
      expect(() {
        array.getRange(0, 4);
      }, throwsRangeError);
      expect(() {
        array.setRange(0, 4, []);
      }, throwsRangeError);
      array.setRange(0, 3, [false, true, true, true], 1);
      expect(array[0], true);
      expect(array[1], true);
      expect(array[2], true);
      expect(() {
        final _ = array[-1];
      }, throwsRangeError);
      expect(() {
        array[-1] = false;
      }, throwsRangeError);
      expect(() {
        array[3] = false;
      }, throwsRangeError);
    });
  });
  testRunner('Java char array', () {
    using((arena) {
      final array = JCharArray(3)..releasedBy(arena);
      var counter = 0;
      for (final element in array.asDart()) {
        expect(element, array[counter]);
        ++counter;
      }
      expect(counter, array.length);
      expect(array.length, 3);
      array[0] = 1;
      array[1] = 2;
      array[2] = 3 + 256 * 256 * 5; // Truncates the input.
      expect(array[0], 1);
      expect(array[1], 2);
      expect(array[2], 3);
      final firstTwo = array.getRange(0, 2);
      expect(firstTwo.length, 2);
      expect(firstTwo.elementSizeInBytes, sizeOf<JCharMarker>());
      expect(firstTwo[0], 1);
      expect(firstTwo[1], 2);
      expect(() {
        array.getRange(0, 4);
      }, throwsRangeError);
      expect(() {
        array.setRange(0, 4, []);
      }, throwsRangeError);
      array.setRange(0, 3, [4, 5, 6, 7], 1);
      expect(array[0], 5);
      expect(array[1], 6);
      expect(array[2], 7);
      expect(() {
        final _ = array[-1];
      }, throwsRangeError);
      expect(() {
        array[-1] = 4;
      }, throwsRangeError);
      expect(() {
        array[3] = 4;
      }, throwsRangeError);
    });
  });
  testRunner('Java byte array', () {
    using((arena) {
      expect(JByteArray.of([]).asDart(), isEmpty);
      expect(JByteArray.of([1]).asDart(), containsAllInOrder([1]));
      expect(JByteArray.of([1, 2]).asDart(), containsAllInOrder([1, 2]));
      expect(JByteArray.of([-1, -2]).asDart(), containsAllInOrder([-1, -2]));
      expect(JByteArray.of([127, 128, 129]).asDart(),
          containsAllInOrder([127, -128, -127]));

      final array = JByteArray(3)..releasedBy(arena);
      var counter = 0;
      for (final element in array.asDart()) {
        expect(element, array[counter]);
        ++counter;
      }
      expect(counter, array.length);
      expect(array.length, 3);
      array[0] = 1;
      array[1] = 2;
      array[2] = 3 + 256 * 5; // Truncates the input.;
      expect(array[0], 1);
      expect(array[1], 2);
      expect(array[2], 3);
      final firstTwo = array.getRange(0, 2);
      expect(firstTwo.length, 2);
      expect(firstTwo.elementSizeInBytes, sizeOf<JByteMarker>());
      expect(firstTwo[0], 1);
      expect(firstTwo[1], 2);
      expect(() {
        array.getRange(0, 4);
      }, throwsRangeError);
      expect(() {
        array.setRange(0, 4, []);
      }, throwsRangeError);
      array.setRange(0, 3, [4, 5, 6, 7], 1);
      expect(array[0], 5);
      expect(array[1], 6);
      expect(array[2], 7);
      expect(() {
        final _ = array[-1];
      }, throwsRangeError);
      expect(() {
        array[-1] = 4;
      }, throwsRangeError);
      expect(() {
        array[3] = 4;
      }, throwsRangeError);
    });
  });
  testRunner('Java short array', () {
    using((arena) {
      final array = JShortArray(3)..releasedBy(arena);
      var counter = 0;
      for (final element in array.asDart()) {
        expect(element, array[counter]);
        ++counter;
      }
      expect(counter, array.length);
      expect(array.length, 3);
      array[0] = 1;
      array[1] = 2;
      array[2] = 3 + 256 * 256 * 5; // Truncates the input.
      expect(array[0], 1);
      expect(array[1], 2);
      expect(array[2], 3);
      final firstTwo = array.getRange(0, 2);
      expect(firstTwo.length, 2);
      expect(firstTwo.elementSizeInBytes, sizeOf<JShortMarker>());
      expect(firstTwo[0], 1);
      expect(firstTwo[1], 2);
      expect(() {
        array.getRange(0, 4);
      }, throwsRangeError);
      expect(() {
        array.setRange(0, 4, []);
      }, throwsRangeError);
      array.setRange(0, 3, [4, 5, 6, 7], 1);
      expect(array[0], 5);
      expect(array[1], 6);
      expect(array[2], 7);
      expect(() {
        final _ = array[-1];
      }, throwsRangeError);
      expect(() {
        array[-1] = 4;
      }, throwsRangeError);
      expect(() {
        array[3] = 4;
      }, throwsRangeError);
    });
  });
  testRunner('Java int array', () {
    using((arena) {
      final array = JIntArray(3)..releasedBy(arena);
      var counter = 0;
      for (final element in array.asDart()) {
        expect(element, array[counter]);
        ++counter;
      }
      expect(counter, array.length);
      expect(array.length, 3);
      array[0] = 1;
      array[1] = 2;
      array[2] = 3 + 256 * 256 * 256 * 256 * 5; // Truncates the input.
      expect(array[0], 1);
      expect(array[1], 2);
      expect(array[2], 3);
      final firstTwo = array.getRange(0, 2);
      expect(firstTwo.length, 2);
      expect(firstTwo.elementSizeInBytes, sizeOf<JIntMarker>());
      expect(firstTwo[0], 1);
      expect(firstTwo[1], 2);
      expect(() {
        array.getRange(0, 4);
      }, throwsRangeError);
      expect(() {
        array.setRange(0, 4, []);
      }, throwsRangeError);
      array.setRange(0, 3, [4, 5, 6, 7], 1);
      expect(array[0], 5);
      expect(array[1], 6);
      expect(array[2], 7);
      expect(() {
        final _ = array[-1];
      }, throwsRangeError);
      expect(() {
        array[-1] = 4;
      }, throwsRangeError);
      expect(() {
        array[3] = 4;
      }, throwsRangeError);
    });
  });
  testRunner('Java long array', () {
    using((arena) {
      final array = JLongArray(3)..releasedBy(arena);
      var counter = 0;
      for (final element in array.asDart()) {
        expect(element, array[counter]);
        ++counter;
      }
      expect(counter, array.length);
      expect(array.length, 3);
      array[0] = 1;
      array[1] = 2;
      array[2] = 3 + 256 * 256 * 256 * 256 * 5;
      expect(array[0], 1);
      expect(array[1], 2);
      expect(array[2], 3 + 256 * 256 * 256 * 256 * 5);
      final firstTwo = array.getRange(0, 2);
      expect(firstTwo.length, 2);
      expect(firstTwo.elementSizeInBytes, sizeOf<JLongMarker>());
      expect(firstTwo[0], 1);
      expect(firstTwo[1], 2);
      expect(() {
        array.getRange(0, 4);
      }, throwsRangeError);
      expect(() {
        array.setRange(0, 4, []);
      }, throwsRangeError);
      array.setRange(0, 3, [4, 5, 6, 7], 1);
      expect(array[0], 5);
      expect(array[1], 6);
      expect(array[2], 7);
      expect(() {
        final _ = array[-1];
      }, throwsRangeError);
      expect(() {
        array[-1] = 4;
      }, throwsRangeError);
      expect(() {
        array[3] = 4;
      }, throwsRangeError);
    });
  });
  const epsilon = 1e-6;
  testRunner('Java float array', () {
    using((arena) {
      final array = JFloatArray(3)..releasedBy(arena);
      var counter = 0;
      for (final element in array.asDart()) {
        expect(element, array[counter]);
        ++counter;
      }
      expect(counter, array.length);
      expect(array.length, 3);
      array[0] = 0.5;
      array[1] = 2;
      array[2] = 3;
      expect(array[0], closeTo(0.5, epsilon));
      expect(array[1], closeTo(2, epsilon));
      expect(array[2], closeTo(3, epsilon));
      final firstTwo = array.getRange(0, 2);
      expect(firstTwo.length, 2);
      expect(firstTwo.elementSizeInBytes, sizeOf<JFloatMarker>());
      expect(firstTwo[0], closeTo(0.5, epsilon));
      expect(firstTwo[1], closeTo(2, epsilon));
      expect(() {
        array.getRange(0, 4);
      }, throwsRangeError);
      expect(() {
        array.setRange(0, 4, []);
      }, throwsRangeError);
      array.setRange(0, 3, [4, 5, 6, 7], 1);
      expect(array[0], closeTo(5, epsilon));
      expect(array[1], closeTo(6, epsilon));
      expect(array[2], closeTo(7, epsilon));
      expect(() {
        final _ = array[-1];
      }, throwsRangeError);
      expect(() {
        array[-1] = 4;
      }, throwsRangeError);
      expect(() {
        array[3] = 4;
      }, throwsRangeError);
    });
  });
  testRunner('Java double array', () {
    using((arena) {
      final array = JDoubleArray(3)..releasedBy(arena);
      var counter = 0;
      for (final element in array.asDart()) {
        expect(element, array[counter]);
        ++counter;
      }
      expect(counter, array.length);
      expect(array.length, 3);
      array[0] = 0.5;
      array[1] = 2;
      array[2] = 3;
      expect(array[0], closeTo(0.5, epsilon));
      expect(array[1], closeTo(2, epsilon));
      expect(array[2], closeTo(3, epsilon));
      final firstTwo = array.getRange(0, 2);
      expect(firstTwo.length, 2);
      expect(firstTwo.elementSizeInBytes, sizeOf<JDoubleMarker>());
      expect(firstTwo[0], closeTo(0.5, epsilon));
      expect(firstTwo[1], closeTo(2, epsilon));
      expect(() {
        array.getRange(0, 4);
      }, throwsRangeError);
      expect(() {
        array.setRange(0, 4, []);
      }, throwsRangeError);
      array.setRange(0, 3, [4, 5, 6, 7], 1);
      expect(array[0], closeTo(5, epsilon));
      expect(array[1], closeTo(6, epsilon));
      expect(array[2], closeTo(7, epsilon));
      expect(() {
        final _ = array[-1];
      }, throwsRangeError);
      expect(() {
        array[-1] = 4;
      }, throwsRangeError);
      expect(() {
        array[3] = 4;
      }, throwsRangeError);
    });
  });
  testRunner('Java string array', () {
    using((arena) {
      final array = JArray.withLength(JString.type, 3)..releasedBy(arena);
      var counter = 0;
      for (final element in array.asDart()) {
        expect(element, array[counter]);
        ++counter;
      }
      expect(counter, array.length);
      expect(array.length, 3);
      array[0] = 'حس'.toJString()..releasedBy(arena);
      array[1] = '\$'.toJString()..releasedBy(arena);
      array[2] = '33'.toJString()..releasedBy(arena);
      expect(array[0]!.toDartString(releaseOriginal: true), 'حس');
      expect(array[1]!.toDartString(releaseOriginal: true), '\$');
      expect(array[2]!.toDartString(releaseOriginal: true), '33');
      array.setRange(
        0,
        3,
        [
          '44'.toJString()..releasedBy(arena),
          '55'.toJString()..releasedBy(arena),
          '66'.toJString()..releasedBy(arena),
          '77'.toJString()..releasedBy(arena),
        ],
        1,
      );
      expect(array[0]!.toDartString(releaseOriginal: true), '55');
      expect(array[1]!.toDartString(releaseOriginal: true), '66');
      expect(array[2]!.toDartString(releaseOriginal: true), '77');
      expect(() {
        final _ = array[-1];
      }, throwsRangeError);
      expect(() {
        array[-1] = '44'.toJString()..releasedBy(arena);
      }, throwsRangeError);
      expect(() {
        array[3] = '44'.toJString()..releasedBy(arena);
      }, throwsRangeError);
    });
  });
  testRunner('Java object array', () {
    using((arena) {
      final array = JArray.withLength(JObject.type, 3)..releasedBy(arena);
      var counter = 0;
      for (final element in array.asDart()) {
        expect(element, array[counter]);
        ++counter;
      }
      expect(counter, array.length);
      expect(array.length, 3);
      expect(array[0], isNull);
      expect(array[1], isNull);
      expect(array[2], isNull);
    });
  });
  testRunner('Java 2d array', () {
    using((arena) {
      final array = JIntArray(3)..releasedBy(arena);
      array[0] = 1;
      array[1] = 2;
      array[2] = 3;
      final twoDimArray = JArray.withLength(JIntArray.type, 3)
        ..releasedBy(arena);
      expect(twoDimArray.length, 3);
      twoDimArray[0] = array;
      twoDimArray[1] = array;
      twoDimArray[2] = array;
      for (var i = 0; i < 3; ++i) {
        expect(twoDimArray[i]![0], 1);
        expect(twoDimArray[i]![1], 2);
        expect(twoDimArray[i]![2], 3);
      }
      twoDimArray[2]![2] = 4;
      expect(twoDimArray[2]![2], 4);
    });
  });
  testRunner('JArray.filled', () {
    using((arena) {
      final string = 'abc'.toJString()..releasedBy(arena);
      final array = JArray.filled(3, string)..releasedBy(arena);
      expect(
        () => JArray.filled(-3, 'abc'.toJString()..releasedBy(arena)),
        throwsA(isA<RangeError>()),
      );
      expect(array.length, 3);
      expect(array[0].toDartString(releaseOriginal: true), 'abc');
      expect(array[1].toDartString(releaseOriginal: true), 'abc');
      expect(array[2].toDartString(releaseOriginal: true), 'abc');
    });
  });
  testRunner('JArray.of', () {
    using((arena) {
      final array1 = JArray.of(JString.type, [
        'apple'.toJString()..releasedBy(arena),
        'banana'.toJString()..releasedBy(arena)
      ])
        ..releasedBy(arena);
      expect(array1.length, 2);
      expect(array1[0].toDartString(releaseOriginal: true), 'apple');
      expect(array1[1].toDartString(releaseOriginal: true), 'banana');

      final array2 = JArray.of(JString.type, [
        'apple'.toJString()..releasedBy(arena),
        null,
        'banana'.toJString()..releasedBy(arena)
      ]);
      expect(array2.length, 3);
      expect(array2[0]!.toDartString(releaseOriginal: true), 'apple');
      expect(array2[1], isNull);
      expect(array2[2]!.toDartString(releaseOriginal: true), 'banana');

      final array3 = JArray.of<JObject>(JString.type, []);
      expect(array3.length, 0);

      final array4 = JArray.of<JObject?>(JString.type, []);
      expect(array4.length, 0);
    });
  });
  testRunner('JArray of JByte', () {
    using((arena) {
      final arr = JArray.withLength(JByte.type, 1)..releasedBy(arena);
      expect(arr[0], isNull);
    });
  });
  testRunner('JArray of JShort', () {
    using((arena) {
      final arr = JArray.withLength(JShort.type, 1)..releasedBy(arena);
      expect(arr[0], isNull);
    });
  });
  testRunner('JArray of JInteger', () {
    using((arena) {
      final arr = JArray.withLength(JInteger.type, 1)..releasedBy(arena);
      expect(arr[0], isNull);
    });
  });
  testRunner('JArray of JCharacter', () {
    using((arena) {
      final arr = JArray.withLength(JCharacter.type, 1)..releasedBy(arena);
      expect(arr[0], isNull);
    });
  });
  testRunner('JArray of JLong', () {
    using((arena) {
      final arr = JArray.withLength(JLong.type, 1)..releasedBy(arena);
      expect(arr[0], isNull);
    });
  });
  testRunner('JArray of JFloat', () {
    using((arena) {
      final arr = JArray.withLength(JFloat.type, 1)..releasedBy(arena);
      expect(arr[0], isNull);
    });
  });
  testRunner('JArray of JDouble', () {
    using((arena) {
      final arr = JArray.withLength(JDouble.type, 1)..releasedBy(arena);
      expect(arr[0], isNull);
    });
  });
  testRunner('JArray of JBoolean', () {
    using((arena) {
      final arr = JArray.withLength(JBoolean.type, 1)..releasedBy(arena);
      expect(arr[0], isNull);
    });
  });
  testRunner('JArray of JSet', () {
    using((arena) {
      final arr = JArray.withLength(JSet.type, 1)..releasedBy(arena);
      expect(arr[0], isNull);
    });
  });
  testRunner('JArray of JList', () {
    using((arena) {
      final arr = JArray.withLength(JList.type, 1)..releasedBy(arena);
      expect(arr[0], isNull);
    });
  });
  testRunner('JArray of JMap', () {
    using((arena) {
      final arr = JArray.withLength(JMap.type, 1)..releasedBy(arena);
      expect(arr[0], isNull);
    });
  });
  testRunner('JArray of JIterator', () {
    using((arena) {
      final arr = JArray.withLength(JIterator.type, 1)..releasedBy(arena);
      expect(arr[0], isNull);
    });
  });

  group('global reference leaks', () {
    testRunner('asDart().contains does not leak elements', () {
      using((arena) {
        final elem1 = 'array-contains-1'.toJString();
        final elem1WeakRef = makeWeakRef(elem1, arena);
        final elem2 = 'array-contains-2'.toJString();
        final elem2WeakRef = makeWeakRef(elem2, arena);
        final array = JArray.of(JString.type, [elem1, elem2]);
        elem1.release();
        elem2.release();

        final target = 'array-contains-2'.toJString()..releasedBy(arena);
        expect(array.asDart().contains(target), isTrue);

        array.release();
        expectCollected(
          [elem1WeakRef, elem2WeakRef],
          reason: '_JArrayListView.contains leaked element global reference',
        );
      });
    });

    testRunner('asDart().indexOf does not leak elements', () {
      using((arena) {
        final elem1 = 'array-indexOf-1'.toJString();
        final elem1WeakRef = makeWeakRef(elem1, arena);
        final elem2 = 'array-indexOf-2'.toJString();
        final elem2WeakRef = makeWeakRef(elem2, arena);
        final array = JArray.of(JString.type, [elem1, elem2]);
        elem1.release();
        elem2.release();

        final view = array.asDart();
        final target = 'array-indexOf-2'.toJString()..releasedBy(arena);
        expect(view.indexOf(target), 1);
        expect(view.indexOf(target, -1), 1);
        expect(view.indexOf(target, 2), -1);
        expect((view as List<Object>).indexOf(123), -1);

        array.release();
        expectCollected(
          [elem1WeakRef, elem2WeakRef],
          reason: '_JArrayListView.indexOf leaked element global reference',
        );
      });
    });

    testRunner('asDart().lastIndexOf does not leak elements', () {
      using((arena) {
        final elem1 = 'array-lastIndexOf-1'.toJString();
        final elem1WeakRef = makeWeakRef(elem1, arena);
        final elem2 = 'array-lastIndexOf-2'.toJString();
        final elem2WeakRef = makeWeakRef(elem2, arena);
        final array = JArray.of(JString.type, [elem1, elem2]);
        elem1.release();
        elem2.release();

        final view = array.asDart();
        final target = 'array-lastIndexOf-1'.toJString()..releasedBy(arena);
        expect(view.lastIndexOf(target), 0);
        expect(view.lastIndexOf(target, -1), -1);
        expect(view.lastIndexOf(target, 5), 0);
        expect((view as List<Object>).lastIndexOf(123), -1);

        array.release();
        expectCollected(
          [elem1WeakRef, elem2WeakRef],
          reason: '_JArrayListView.lastIndexOf leaked element global reference',
        );
      });
    });

    testRunner('asDart().shuffle does not leak elements', () {
      using((arena) {
        final elem1 = 'array-shuffle-1'.toJString();
        final elem1WeakRef = makeWeakRef(elem1, arena);
        final elem2 = 'array-shuffle-2'.toJString();
        final elem2WeakRef = makeWeakRef(elem2, arena);
        final elem3 = 'array-shuffle-3'.toJString();
        final elem3WeakRef = makeWeakRef(elem3, arena);
        final array = JArray.of(JString.type, [elem1, elem2, elem3]);
        elem1.release();
        elem2.release();
        elem3.release();

        final view = array.asDart();
        view.shuffle(Random(0));
        expect(
          view.join(',').split(',').toSet(),
          {'array-shuffle-1', 'array-shuffle-2', 'array-shuffle-3'},
        );
        array.release();

        expectCollected(
          [elem1WeakRef, elem2WeakRef, elem3WeakRef],
          reason: '_JArrayListView.shuffle leaked element global reference',
        );
      });
    });

    testRunner('asDart().sort does not leak elements', () {
      using((arena) {
        final elem1 = 'array-sort-b'.toJString();
        final elem1WeakRef = makeWeakRef(elem1, arena);
        final elem2 = 'array-sort-a'.toJString();
        final elem2WeakRef = makeWeakRef(elem2, arena);
        final array = JArray.of(JString.type, [elem1, elem2]);
        elem1.release();
        elem2.release();

        final view = array.asDart();
        view.sort(
          (a, b) => a.toDartString().compareTo(b.toDartString()),
        );
        expect(view.join(', '), 'array-sort-a, array-sort-b');
        array.release();

        expectCollected(
          [elem1WeakRef, elem2WeakRef],
          reason: '_JArrayListView.sort leaked element global reference',
        );
      });
    });

    testRunner('asDart().sort does not leak when compare throws', () {
      using((arena) {
        final elem1 = 'array-sort-throw-1'.toJString();
        final elem1Weak = makeWeakRef(elem1, arena);
        final elem2 = 'array-sort-throw-2'.toJString();
        final elem2Weak = makeWeakRef(elem2, arena);
        final array = JArray.of(JString.type, [elem1, elem2]);
        elem1.release();
        elem2.release();

        expect(
          () => array.asDart().sort(
                (a, b) => throw StateError('compare fail'),
              ),
          throwsStateError,
        );
        array.release();

        expectCollected([elem1Weak, elem2Weak]);
      });
    });

    testRunner(
        'asDart().setRange and setAll do not leak and handle overlapping '
        'ranges', () {
      using((arena) {
        final a = 'arr-sr-a'.toJString();
        final b = 'arr-sr-b'.toJString();
        final c = 'arr-sr-c'.toJString();
        final d = 'arr-sr-d'.toJString();
        final aWeak = makeWeakRef(a, arena);
        final bWeak = makeWeakRef(b, arena);
        final cWeak = makeWeakRef(c, arena);
        final dWeak = makeWeakRef(d, arena);
        final array = JArray.of(JString.type, [a, b, c, d]);
        a.release();
        b.release();
        c.release();
        d.release();

        final view = array.asDart();
        // Overlapping right shift on self.
        view.setRange(1, 4, view, 0);
        expect(view.join(', '), 'arr-sr-a, arr-sr-a, arr-sr-b, arr-sr-c');
        expect(isJavaObjectCollected(dWeak), isTrue);

        // Overlapping left shift via aliased view.
        view.setRange(0, 3, array.asDart(), 1);
        expect(view.join(', '), 'arr-sr-a, arr-sr-b, arr-sr-c, arr-sr-c');

        // Copy from JList adapter.
        final x = 'arr-sr-x'.toJString();
        final y = 'arr-sr-y'.toJString();
        final xWeak = makeWeakRef(x, arena);
        final yWeak = makeWeakRef(y, arena);
        final jlist = [x, y].toJList()..releasedBy(arena);
        x.release();
        y.release();

        view.setRange(0, 2, jlist.asDart());
        expect(view.join(', '), 'arr-sr-x, arr-sr-y, arr-sr-c, arr-sr-c');

        view.setAll(2, jlist.asDart());
        expect(view.join(', '), 'arr-sr-x, arr-sr-y, arr-sr-x, arr-sr-y');

        view.setAll(0, view);
        expect(view.join(', '), 'arr-sr-x, arr-sr-y, arr-sr-x, arr-sr-y');

        array.release();
        jlist.clear();
        expectCollected([aWeak, bWeak, cWeak, xWeak, yWeak]);
      });
    });

    testRunner('asDart().join and toString handle null elements without leaks',
        () {
      using((arena) {
        final elem = 'nullable-arr-elem'.toJString();
        final elemWeak = makeWeakRef(elem, arena);
        final array = JArray.of<JString?>(JString.type, [elem, null]);
        elem.release();

        final view = array.asDart();
        expect(view.join(', '), 'nullable-arr-elem, null');
        expect(view.toString(), '[nullable-arr-elem, null]');

        array.release();
        expectCollected([elemWeak]);
      });
    });

    testRunner('asDart().join does not leak elements', () {
      using((arena) {
        final elem1 = 'array-join-1'.toJString();
        final elem1WeakRef = makeWeakRef(elem1, arena);
        final elem2 = 'array-join-2'.toJString();
        final elem2WeakRef = makeWeakRef(elem2, arena);
        final array = JArray.of(JString.type, [elem1, elem2]);
        elem1.release();
        elem2.release();

        expect(array.asDart().join(', '), 'array-join-1, array-join-2');
        array.release();

        expectCollected(
          [elem1WeakRef, elem2WeakRef],
          reason: '_JArrayListView.join leaked element global reference',
        );
      });
    });

    testRunner('asDart().toString does not leak elements', () {
      using((arena) {
        final elem1 = 'array-toString-1'.toJString();
        final elem1WeakRef = makeWeakRef(elem1, arena);
        final array = JArray.of(JString.type, [elem1]);
        elem1.release();

        expect(array.asDart().toString(), '[array-toString-1]');
        array.release();

        expectCollected(
          [elem1WeakRef],
          reason: '_JArrayListView.toString leaked element global reference',
        );
      });
    });

    testRunner(
        'asDart().setRange with JSet adapter works without leaks and throws '
        'StateError when short', () {
      using((arena) {
        final d1 = 'arr-nl-d1'.toJString();
        final d2 = 'arr-nl-d2'.toJString();
        final s1 = 'arr-nl-s1'.toJString();
        final s2 = 'arr-nl-s2'.toJString();
        final weaks = [
          for (final obj in [d1, d2, s1, s2]) makeWeakRef(obj, arena),
        ];
        final array = JArray.of(JString.type, [d1, d2]);
        final jset = {s1, s2}.toJSet()..releasedBy(arena);
        d1.release();
        d2.release();
        s1.release();
        s2.release();

        final view = array.asDart();
        view.setRange(0, 1, jset.asDart(), 1);
        expect(
          view[0].toDartString(releaseOriginal: true),
          anyOf('arr-nl-s1', 'arr-nl-s2'),
        );
        expect(() => view.setRange(0, 2, jset.asDart(), 1), throwsStateError);

        array.release();
        jset.clear();
        expectCollected(
          weaks,
          reason: '_JArrayListView.setRange leaked JSet adapter references',
        );
      });
    });

    testRunner('asDart().toSet does not leak duplicate elements', () {
      using((arena) {
        final elem1 = 'dup-arr-elem'.toJString();
        final elem2 = 'dup-arr-elem'.toJString();
        final elem1Weak = makeWeakRef(elem1, arena);
        final elem2Weak = makeWeakRef(elem2, arena);
        final array = JArray.of(JString.type, [elem1, elem2]);
        elem1.release();
        elem2.release();

        final set = array.asDart().toSet();
        expect(set.length, 1);
        for (final e in set) {
          e.release();
        }

        array.release();
        expectCollected(
          [elem1Weak, elem2Weak],
          reason: '_JArrayListView.toSet leaked duplicate element global '
              'reference',
        );
      });
    });

    testRunner('JArray.of does not leak elements from JList adapter', () {
      using((arena) {
        final elem1 = 'arr-of-list-1'.toJString();
        final elem2 = 'arr-of-list-2'.toJString();
        final elem1Weak = makeWeakRef(elem1, arena);
        final elem2Weak = makeWeakRef(elem2, arena);
        final jlist = [elem1, elem2].toJList()..releasedBy(arena);
        elem1.release();
        elem2.release();

        final array = JArray.of(JString.type, jlist.asDart());
        expect(array.asDart().join(', '), 'arr-of-list-1, arr-of-list-2');

        array.release();
        jlist.clear();
        expectCollected(
          [elem1Weak, elem2Weak],
          reason: 'JArray.of leaked elements iterated from JList adapter',
        );
      });
    });

    testRunner(
        'JArray.setRange with JSet adapter does not leak truncated elements '
        'or JIterator', () {
      using((arena) {
        final elem1 = 'arr-sr-set-1'.toJString();
        final elem2 = 'arr-sr-set-2'.toJString();
        final elem1Weak = makeWeakRef(elem1, arena);
        final elem2Weak = makeWeakRef(elem2, arena);
        final jset = {elem1, elem2}.toJSet();
        elem1.release();
        elem2.release();
        final setWeak = makeWeakRef(jset, arena);

        final array = JArray.withLength(JString.type, 2);
        array.setRange(0, 1, jset.asDart());
        expect(
          array[0]!.toDartString(releaseOriginal: true),
          anyOf('arr-sr-set-1', 'arr-sr-set-2'),
        );

        array.release();
        jset.release();
        expectCollected(
          [setWeak, elem1Weak, elem2Weak],
          reason: 'JArray.setRange leaked elements or JIterator from JSet '
              'adapter',
        );
      });
    });

    testRunner('JArray.setRange writes at start offset', () {
      using((arena) {
        final array = JArray.of(JString.type, [
          'a'.toJString()..releasedBy(arena),
          'b'.toJString()..releasedBy(arena),
          'c'.toJString()..releasedBy(arena),
        ])
          ..releasedBy(arena);

        array.setRange(1, 3, [
          'x'.toJString()..releasedBy(arena),
          'y'.toJString()..releasedBy(arena),
        ]);
        expect(array.asDart().join(', '), 'a, x, y');
      });
    });

    testRunner('JArray.setRange throws StateError on short plain Dart Iterable',
        () {
      using((arena) {
        final array = JArray.of(JString.type, [
          'a'.toJString()..releasedBy(arena),
          'b'.toJString()..releasedBy(arena),
          'c'.toJString()..releasedBy(arena),
        ])
          ..releasedBy(arena);
        final x = 'x'.toJString()..releasedBy(arena);

        expect(() => array.setRange(0, 2, [x]), throwsStateError);
        expect(
          () => array.setRange(0, 2, [x].where((_) => true)),
          throwsStateError,
        );
      });
    });
  });
}
