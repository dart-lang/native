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
    spawnJvm();
  }
  run(testRunner: test);
}

void run({required TestRunnerCallback testRunner}) {
  JMap<JString, JString> testDataMap(Arena arena) {
    return {
      '1'.toJString()..releasedBy(arena): 'One'.toJString()..releasedBy(arena),
      '2'.toJString()..releasedBy(arena): 'Two'.toJString()..releasedBy(arena),
      '3'.toJString()..releasedBy(arena): 'Three'.toJString()
        ..releasedBy(arena),
    }.toJMap()
      ..releasedBy(arena);
  }

  JMap<JString?, JString?> testNullableDataMap(Arena arena) {
    return {
      '1'.toJString()..releasedBy(arena): 'One'.toJString()..releasedBy(arena),
      '2'.toJString()..releasedBy(arena): 'Two'.toJString()..releasedBy(arena),
      '3'.toJString()..releasedBy(arena): null,
      null: null,
    }.toJMap()
      ..releasedBy(arena);
  }

  testRunner('length', () {
    using((arena) {
      final map = testDataMap(arena);
      expect(map.size(), 3);
      expect(map.asDart().length, 3);
    });
  });
  testRunner('[]', () {
    using((arena) {
      final map = testDataMap(arena).asDart();
      // ignore: collection_methods_unrelated_type
      expect(map[1], null);
      expect(
        map['1'.toJString()..releasedBy(arena)]
            ?.toDartString(releaseOriginal: true),
        'One',
      );
      expect(
        map['4'.toJString()..releasedBy(arena)],
        null,
      );
    });
  });
  testRunner('nullable []', () {
    using((arena) {
      final map = testNullableDataMap(arena).asDart();
      // ignore: collection_methods_unrelated_type
      expect(map[1], null);
      expect(
        map['1'.toJString()..releasedBy(arena)]
            ?.toDartString(releaseOriginal: true),
        'One',
      );
      expect(
        map['4'.toJString()..releasedBy(arena)],
        null,
      );
      expect(
        map['3'.toJString()..releasedBy(arena)],
        null,
      );
      expect(
        map[null],
        null,
      );
    });
  });
  testRunner('[]=', () {
    using((arena) {
      final map = testDataMap(arena).asDart();
      map['0'.toJString()..releasedBy(arena)] = 'Zero'.toJString()
        ..releasedBy(arena);
      expect(
        map['0'.toJString()..releasedBy(arena)]
            ?.toDartString(releaseOriginal: true),
        'Zero',
      );
      expect(map.length, 4);
      map['1'.toJString()..releasedBy(arena)] = 'one!'.toJString()
        ..releasedBy(arena);
      expect(
        map['1'.toJString()..releasedBy(arena)]
            ?.toDartString(releaseOriginal: true),
        'one!',
      );
      expect(map.length, 4);
    });
  });
  testRunner('nullable []=', () {
    using((arena) {
      final map = testNullableDataMap(arena).asDart();
      map['0'.toJString()..releasedBy(arena)] = 'Zero'.toJString()
        ..releasedBy(arena);
      expect(
        map['0'.toJString()..releasedBy(arena)]
            ?.toDartString(releaseOriginal: true),
        'Zero',
      );
      expect(map.length, 5);
      map['1'.toJString()..releasedBy(arena)] = 'one!'.toJString()
        ..releasedBy(arena);
      expect(
        map['1'.toJString()..releasedBy(arena)]
            ?.toDartString(releaseOriginal: true),
        'one!',
      );
      expect(map.length, 5);
      map['1'.toJString()..releasedBy(arena)] = null;
      expect(map['1'.toJString()..releasedBy(arena)], null);
      expect(map.length, 5);
      map[null] = 'null'.toJString()..releasedBy(arena);
      expect(
        map[null]?.toDartString(releaseOriginal: true),
        'null',
      );
    });
  });
  testRunner('addAll', () {
    using((arena) {
      final map = testDataMap(arena).asDart();
      final toAdd = {
        '0'.toJString()..releasedBy(arena): 'Zero'.toJString()
          ..releasedBy(arena),
        '1'.toJString()..releasedBy(arena): 'one!'.toJString()
          ..releasedBy(arena),
      };
      map.addAll(toAdd);
      expect(map.length, 4);
      expect(
        map['0'.toJString()..releasedBy(arena)]
            ?.toDartString(releaseOriginal: true),
        'Zero',
      );
      expect(
        map['1'.toJString()..releasedBy(arena)]
            ?.toDartString(releaseOriginal: true),
        'one!',
      );
      map.addAll({
        '4'.toJString()..releasedBy(arena): 'Four'.toJString()
          ..releasedBy(arena)
      });
      expect(map.length, 5);
    });
  });
  testRunner('clear, isEmpty, isNotEmpty', () {
    using((arena) {
      final map = testDataMap(arena).asDart();
      expect(map.isEmpty, false);
      expect(map.isNotEmpty, true);
      map.clear();
      expect(map.isEmpty, true);
      expect(map.isNotEmpty, false);
    });
  });
  testRunner('containsKey', () {
    using((arena) {
      final map = testDataMap(arena).asDart();
      // ignore: collection_methods_unrelated_type
      expect(map.containsKey(1), false);
      expect(map.containsKey('1'.toJString()..releasedBy(arena)), true);
      expect(map.containsKey('4'.toJString()..releasedBy(arena)), false);
    });
  });
  testRunner('nullable containsKey', () {
    using((arena) {
      final map = testNullableDataMap(arena).asDart();
      // ignore: collection_methods_unrelated_type
      expect(map.containsKey(1), false);
      expect(map.containsKey('1'.toJString()..releasedBy(arena)), true);
      expect(map.containsKey('4'.toJString()..releasedBy(arena)), false);
      expect(map.containsKey(null), true);
    });
  });
  testRunner('containsValue', () {
    using((arena) {
      final map = testDataMap(arena).asDart();
      // ignore: collection_methods_unrelated_type
      expect(map.containsValue(1), false);
      expect(map.containsValue('One'.toJString()..releasedBy(arena)), true);
      expect(map.containsValue('Four'.toJString()..releasedBy(arena)), false);
    });
  });
  testRunner('nullable containsValue', () {
    using((arena) {
      final map = testNullableDataMap(arena).asDart();
      // ignore: collection_methods_unrelated_type
      expect(map.containsValue(1), false);
      expect(map.containsValue('One'.toJString()..releasedBy(arena)), true);
      expect(map.containsValue('Four'.toJString()..releasedBy(arena)), false);
      expect(map.containsValue(null), true);
    });
  });
  testRunner('keys', () {
    using((arena) {
      final map = testDataMap(arena).asDart();
      final keys = map.keys;
      expect(
        keys
            .map((element) => element.toDartString(releaseOriginal: true))
            .toSet(),
        {'1', '2', '3'},
      );
    });
  });
  testRunner('remove', () {
    using((arena) {
      final map = testDataMap(arena).asDart();
      // ignore: collection_methods_unrelated_type
      expect(map.remove(1), null);
      expect(map.remove('4'.toJString()..releasedBy(arena)), null);
      expect(map.length, 3);
      expect(
        map
            .remove('3'.toJString()..releasedBy(arena))
            ?.toDartString(releaseOriginal: true),
        'Three',
      );
      expect(map.length, 2);
    });
  });
  testRunner('nullable remove', () {
    using((arena) {
      final map = testNullableDataMap(arena).asDart();
      // ignore: collection_methods_unrelated_type
      expect(map.remove(1), null);
      expect(map.remove('4'.toJString()..releasedBy(arena)), null);
      expect(map.length, 4);
      expect(
        map
            .remove('3'.toJString()..releasedBy(arena))
            ?.toDartString(releaseOriginal: true),
        null,
      );
      expect(map.length, 3);
      expect(
        map.remove(null),
        null,
      );
      expect(map.length, 2);
    });
  });
  testRunner('[]= / addAll / keys / values / clear do not leak', () {
    using((arena) {
      final (jmap, refs) = makeTrackedJMap({'a': '1', 'b': '2'}, arena);
      final mapRef = makeWeakRef(jmap, arena);
      jmap.use((jmap) {
        final map = jmap.asDart();
        expect(map.isEmpty, isFalse);
        'a'.toJString().use((a) => 'x'.toJString().use((x) => map[a] = x));
        expectCollected([refs[1]]);
        expect('b'.toJString().use(map.containsKey), isTrue);
        expect('2'.toJString().use(map.containsValue), isTrue);
        map.addAll(map);
        expect(map.keys.length, 2);
        expect(map.keys.isEmpty, isFalse);
        expect('b'.toJString().use(map.keys.contains), isTrue);
        expect(map.values.length, 2);
        expect(map.values.isEmpty, isFalse);
        expect('2'.toJString().use(map.values.contains), isTrue);
        for (final k in map.keys) {
          k.release();
        }
        for (final v in map.values) {
          v.release();
        }
        'b'.toJString().use(map.remove)?.release();
        expectCollected([refs[2], refs[3]]);
        map.clear();
        expect(map.isEmpty, isTrue);
      });
      expectCollected([mapRef, ...refs]);
    });
  });
  testRunner('containsValue checks V (not K) on ConcurrentHashMap', () {
    using((arena) {
      final chmClass = JClass.forName('java/util/concurrent/ConcurrentHashMap')
        ..releasedBy(arena);
      final chm = (chmClass.constructorId('()V')(chmClass, [])
          as JMap<JString?, JString>)
        ..releasedBy(arena);
      final map = chm.asDart();
      'k'.toJString().use((k) => 'v'.toJString().use((v) => map[k] = v));
      final Map<Object?, Object?> mapAsObj = map;
      expect(mapAsObj.containsValue(null), isFalse);
      expect(mapAsObj.containsValue(42), isFalse);
    });
  });
  testRunner('forEach and map work on access-ordered LinkedHashMap cleanly',
      () {
    using((arena) {
      final lhmClass = JClass.forName('java/util/LinkedHashMap')
        ..releasedBy(arena);
      final lhmCtor = lhmClass.constructorId('(IFZ)V');
      final jmap = lhmCtor(lhmClass, [JValueInt(16), JValueFloat(0.75), 1])
          as JMap<JString, JString>;
      final mapRef = makeWeakRef(jmap, arena);
      jmap.use((jmap) {
        final map = jmap.asDart();
        'a'.toJString().use((k) => '1'.toJString().use((v) => map[k] = v));
        'b'.toJString().use((k) => '2'.toJString().use((v) => map[k] = v));

        final owned = <(JString, JString)>[];
        map.forEach((k, v) => owned.add((k, v)));
        expect(
          [
            for (final (k, v) in owned)
              '${k.toDartString(releaseOriginal: true)}='
                  '${v.toDartString(releaseOriginal: true)}',
          ],
          ['a=1', 'b=2'],
        );

        final mapped = map.map((k, v) => MapEntry(
              k.toDartString(releaseOriginal: true),
              v.toDartString(releaseOriginal: true),
            ));
        expect(mapped, {'a': '1', 'b': '2'});

        expect(
          () => map.forEach((k, v) {
            k.release();
            v.release();
            throw StateError('stop');
          }),
          throwsStateError,
        );
      });
      expectCollected([mapRef]);
    });
  });
  testRunner('toJMap releases allocated JHashMap if addAll throws', () {
    using((arena) {
      late final JObject keyRef;
      late final JObject valRef;
      final badMap = _ThrowingMap(() {
        final k = 'k'.toJString();
        final v = 'v'.toJString();
        keyRef = makeWeakRef(k, arena);
        valRef = makeWeakRef(v, arena);
        return (k, v);
      });
      expect(badMap.toJMap, throwsStateError);
      expectCollected([keyRef, valRef]);
    });
  });
}

final class _ThrowingMap extends MapBase<JString, JString> {
  final (JString, JString) Function() _firstEntry;
  _ThrowingMap(this._firstEntry);

  @override
  void forEach(void Function(JString key, JString value) action) {
    final (k, v) = _firstEntry();
    try {
      action(k, v);
    } finally {
      k.release();
      v.release();
    }
    throw StateError('boom');
  }

  @override
  JString? operator [](Object? key) => null;
  @override
  void operator []=(JString key, JString value) {}
  @override
  void clear() {}
  @override
  Iterable<JString> get keys => const [];
  @override
  JString? remove(Object? key) => null;
}
