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

  group('global reference leaks', () {
    testRunner('operator []= does not leak replaced value', () {
      using((arena) {
        final key = 'map-key'.toJString()..releasedBy(arena);
        final oldVal = 'old-map-value'.toJString();
        final oldValWeakRef = makeWeakRef(oldVal, arena);
        final newVal = 'new-map-value'.toJString();
        final jmap = {key: oldVal}.toJMap()..releasedBy(arena);
        oldVal.release();

        expect(isJavaObjectCollected(oldValWeakRef), isFalse);

        jmap.asDart()[key] = newVal;
        newVal.release();

        expect(
          isJavaObjectCollected(oldValWeakRef),
          isTrue,
          reason: '_JMapAdapter.operator []= leaked the replaced value global '
              'reference',
        );
      });
    });

    testRunner('keys iteration does not leak keySet or iterator', () {
      using((arena) {
        final key = 'iter-map-key'.toJString();
        final keyWeakRef = makeWeakRef(key, arena);
        final val = 'iter-map-val'.toJString();
        final jmap = {key: val}.toJMap();
        key.release();
        val.release();
        final mapWeakRef = makeWeakRef(jmap, arena);

        final keys = <String>[];
        for (final k in jmap.asDart().keys) {
          keys.add(k.toDartString(releaseOriginal: true));
        }
        expect(keys, ['iter-map-key']);

        expect(isJavaObjectCollected(mapWeakRef), isFalse);
        expect(isJavaObjectCollected(keyWeakRef), isFalse);

        jmap.clear();
        jmap.release();

        expect(
          isJavaObjectCollected(keyWeakRef),
          isTrue,
          reason: '_JMapAdapter.keys retained an extra key global reference',
        );
        expect(
          isJavaObjectCollected(mapWeakRef),
          isTrue,
          reason: '_JMapAdapter.keys leaked keySet or JIterator global '
              'reference',
        );
      });
    });

    testRunner('values iteration does not leak values collection or iterator',
        () {
      using((arena) {
        final key = 'iter-val-key'.toJString();
        final val = 'iter-val-value'.toJString();
        final valWeakRef = makeWeakRef(val, arena);
        final jmap = {key: val}.toJMap();
        key.release();
        val.release();
        final mapWeakRef = makeWeakRef(jmap, arena);

        final values = <String>[];
        for (final v in jmap.asDart().values) {
          values.add(v.toDartString(releaseOriginal: true));
        }
        expect(values, ['iter-val-value']);

        expect(isJavaObjectCollected(mapWeakRef), isFalse);
        expect(isJavaObjectCollected(valWeakRef), isFalse);

        jmap.clear();
        jmap.release();

        expect(
          isJavaObjectCollected(valWeakRef),
          isTrue,
          reason: '_JMapAdapter.values retained an extra value global '
              'reference',
        );
        expect(
          isJavaObjectCollected(mapWeakRef),
          isTrue,
          reason: '_JMapAdapter.values leaked values collection or JIterator '
              'global reference',
        );
      });
    });

    testRunner('operator [] does not retain extra reference after release', () {
      using((arena) {
        final key = 'get-map-key'.toJString()..releasedBy(arena);
        final val = 'get-map-value'.toJString();
        final valWeakRef = makeWeakRef(val, arena);
        final jmap = {key: val}.toJMap()..releasedBy(arena);
        val.release();

        final fetched = jmap.asDart()[key];
        expect(fetched, isNotNull);
        expect(isJavaObjectCollected(valWeakRef), isFalse);

        jmap.clear();
        expect(isJavaObjectCollected(valWeakRef), isFalse);

        fetched!.release();
        expect(
          isJavaObjectCollected(valWeakRef),
          isTrue,
          reason: '_JMapAdapter.operator [] retained an extra global reference',
        );
      });
    });

    testRunner('remove does not retain extra reference after release', () {
      using((arena) {
        final key = 'remove-map-key'.toJString()..releasedBy(arena);
        final val = 'remove-map-value'.toJString();
        final valWeakRef = makeWeakRef(val, arena);
        final jmap = {key: val}.toJMap()..releasedBy(arena);
        val.release();

        final removed = jmap.asDart().remove(key);
        expect(removed, isNotNull);
        expect(isJavaObjectCollected(valWeakRef), isFalse);

        removed!.release();
        expect(
          isJavaObjectCollected(valWeakRef),
          isTrue,
          reason: '_JMapAdapter.remove retained an extra global reference',
        );
      });
    });

    testRunner('clear does not leak keys or values', () {
      using((arena) {
        final key = 'clear-map-key'.toJString();
        final keyWeakRef = makeWeakRef(key, arena);
        final val = 'clear-map-value'.toJString();
        final valWeakRef = makeWeakRef(val, arena);
        final jmap = {key: val}.toJMap()..releasedBy(arena);
        key.release();
        val.release();

        expect(isJavaObjectCollected(keyWeakRef), isFalse);
        expect(isJavaObjectCollected(valWeakRef), isFalse);

        jmap.asDart().clear();

        expect(
          isJavaObjectCollected(keyWeakRef),
          isTrue,
          reason: '_JMapAdapter.clear leaked key global reference',
        );
        expect(
          isJavaObjectCollected(valWeakRef),
          isTrue,
          reason: '_JMapAdapter.clear leaked value global reference',
        );
      });
    });

    testRunner('addAll (_JMapAdapter fast-path) does not leak keys or values',
        () {
      using((arena) {
        final key1 = 'addAll-map-key-1'.toJString();
        final key1WeakRef = makeWeakRef(key1, arena);
        final oldVal1 = 'addAll-map-old-val-1'.toJString();
        final oldVal1WeakRef = makeWeakRef(oldVal1, arena);
        final newVal1 = 'addAll-map-new-val-1'.toJString();
        final newVal1WeakRef = makeWeakRef(newVal1, arena);
        final key2 = 'addAll-map-key-2'.toJString();
        final key2WeakRef = makeWeakRef(key2, arena);
        final val2 = 'addAll-map-val-2'.toJString();
        final val2WeakRef = makeWeakRef(val2, arena);

        final dest = {key1: oldVal1}.toJMap()..releasedBy(arena);
        final src = {key1: newVal1, key2: val2}.toJMap()..releasedBy(arena);
        key1.release();
        oldVal1.release();
        newVal1.release();
        key2.release();
        val2.release();

        dest.asDart().addAll(src.asDart());
        expect(dest.size(), 2);

        expect(
          isJavaObjectCollected(oldVal1WeakRef),
          isTrue,
          reason: '_JMapAdapter.addAll leaked overwritten value',
        );

        dest.clear();
        src.clear();
        expect(
          isJavaObjectCollected(key1WeakRef),
          isTrue,
          reason: '_JMapAdapter.addAll leaked key global reference',
        );
        expect(
          isJavaObjectCollected(newVal1WeakRef),
          isTrue,
          reason: '_JMapAdapter.addAll leaked value global reference',
        );
        expect(
          isJavaObjectCollected(key2WeakRef),
          isTrue,
          reason: '_JMapAdapter.addAll leaked key global reference',
        );
        expect(
          isJavaObjectCollected(val2WeakRef),
          isTrue,
          reason: '_JMapAdapter.addAll leaked value global reference',
        );
      });
    });

    testRunner('keys.contains does not leak keys or map', () {
      using((arena) {
        final key = 'keys-contains-key'.toJString();
        final keyWeakRef = makeWeakRef(key, arena);
        final val = 'keys-contains-val'.toJString();
        final jmap = {key: val}.toJMap();
        key.release();
        val.release();
        final mapWeakRef = makeWeakRef(jmap, arena);

        final keys = jmap.asDart().keys;
        final target = 'keys-contains-key'.toJString()..releasedBy(arena);
        final missing = 'keys-contains-missing'.toJString()..releasedBy(arena);
        expect(keys.contains(target), isTrue);
        expect(keys.contains(missing), isFalse);
        // ignore: collection_methods_unrelated_type
        expect(keys.contains(123), isFalse);

        jmap.clear();
        jmap.release();
        expect(
          isJavaObjectCollected(keyWeakRef),
          isTrue,
          reason: '_JMapKeySetAdapter.contains leaked key global reference',
        );
        expect(
          isJavaObjectCollected(mapWeakRef),
          isTrue,
          reason: '_JMapKeySetAdapter.contains leaked map/iterator reference',
        );
      });
    });

    testRunner('values.contains does not leak values or map', () {
      using((arena) {
        final key = 'values-contains-key'.toJString();
        final val = 'values-contains-val'.toJString();
        final valWeakRef = makeWeakRef(val, arena);
        final jmap = {key: val}.toJMap();
        key.release();
        val.release();
        final mapWeakRef = makeWeakRef(jmap, arena);

        final values = jmap.asDart().values;
        final target = 'values-contains-val'.toJString()..releasedBy(arena);
        final missing = 'values-contains-missing'.toJString()
          ..releasedBy(arena);
        expect(values.contains(target), isTrue);
        expect(values.contains(missing), isFalse);
        // ignore: collection_methods_unrelated_type
        expect(values.contains(123), isFalse);

        jmap.clear();
        jmap.release();
        expect(
          isJavaObjectCollected(valWeakRef),
          isTrue,
          reason: '_JMapValueCollectionsAdapter.contains leaked value global '
              'reference',
        );
        expect(
          isJavaObjectCollected(mapWeakRef),
          isTrue,
          reason: '_JMapValueCollectionsAdapter.contains leaked map/iterator '
              'reference',
        );
      });
    });

    testRunner('containsValue with K-typed non-V value returns false cleanly',
        () {
      using((arena) {
        final key = 'k-typed-key'.toJString();
        final val = 42.toJInteger();
        final valWeakRef = makeWeakRef(val, arena);
        final jmap = <JString, JInteger>{key: val}.toJMap()..releasedBy(arena);
        key.release();
        val.release();

        final map = jmap.asDart();
        final stringArg = 'k-typed-key'.toJString()..releasedBy(arena);
        final intArg = 42.toJInteger()..releasedBy(arena);
        // ignore: collection_methods_unrelated_type
        expect(map.containsValue(stringArg), isFalse);
        expect(map.containsValue(intArg), isTrue);

        jmap.clear();
        expect(
          isJavaObjectCollected(valWeakRef),
          isTrue,
          reason: '_JMapAdapter.containsValue leaked value global reference',
        );
      });
    });

    testRunner('isEmpty and isNotEmpty do not leak iterator or key', () {
      using((arena) {
        final key = 'isEmpty-map-key'.toJString();
        final keyWeakRef = makeWeakRef(key, arena);
        final val = 'isEmpty-map-val'.toJString();
        final jmap = {key: val}.toJMap();
        key.release();
        val.release();
        final mapWeakRef = makeWeakRef(jmap, arena);

        final map = jmap.asDart();
        expect(map.isEmpty, isFalse);
        expect(map.isNotEmpty, isTrue);

        jmap.clear();
        jmap.release();
        expect(
          isJavaObjectCollected(keyWeakRef),
          isTrue,
          reason: '_JMapAdapter.isEmpty/isNotEmpty leaked first key global '
              'reference',
        );
        expect(
          isJavaObjectCollected(mapWeakRef),
          isTrue,
          reason: '_JMapAdapter.isEmpty/isNotEmpty leaked JIterator global '
              'reference',
        );
      });
    });

    testRunner('keys.isEmpty and keys.isNotEmpty do not leak iterator or key',
        () {
      using((arena) {
        final key = 'keys-isEmpty-key'.toJString();
        final keyWeakRef = makeWeakRef(key, arena);
        final val = 'keys-isEmpty-val'.toJString();
        final jmap = {key: val}.toJMap();
        key.release();
        val.release();
        final mapWeakRef = makeWeakRef(jmap, arena);

        final keys = jmap.asDart().keys;
        expect(keys.isEmpty, isFalse);
        expect(keys.isNotEmpty, isTrue);

        jmap.clear();
        jmap.release();
        expect(
          isJavaObjectCollected(keyWeakRef),
          isTrue,
          reason: '_JMapKeySetAdapter.isEmpty/isNotEmpty leaked first key',
        );
        expect(
          isJavaObjectCollected(mapWeakRef),
          isTrue,
          reason: '_JMapKeySetAdapter.isEmpty/isNotEmpty leaked JIterator',
        );
      });
    });

    testRunner(
        'values.isEmpty and values.isNotEmpty do not leak iterator or value',
        () {
      using((arena) {
        final key = 'values-isEmpty-key'.toJString();
        final val = 'values-isEmpty-val'.toJString();
        final valWeakRef = makeWeakRef(val, arena);
        final jmap = {key: val}.toJMap();
        key.release();
        val.release();
        final mapWeakRef = makeWeakRef(jmap, arena);

        final values = jmap.asDart().values;
        expect(values.isEmpty, isFalse);
        expect(values.isNotEmpty, isTrue);

        jmap.clear();
        jmap.release();
        expect(
          isJavaObjectCollected(valWeakRef),
          isTrue,
          reason: '_JMapValueCollectionsAdapter.isEmpty/isNotEmpty leaked '
              'first value',
        );
        expect(
          isJavaObjectCollected(mapWeakRef),
          isTrue,
          reason: '_JMapValueCollectionsAdapter.isEmpty/isNotEmpty leaked '
              'JIterator',
        );
      });
    });

    testRunner('removeWhere does not leak keys or values', () {
      using((arena) {
        final key1 = 'removeWhere-map-key-1'.toJString();
        final key1WeakRef = makeWeakRef(key1, arena);
        final val1 = 'removeWhere-map-val-1'.toJString();
        final val1WeakRef = makeWeakRef(val1, arena);
        final key2 = 'removeWhere-map-key-2'.toJString();
        final key2WeakRef = makeWeakRef(key2, arena);
        final val2 = 'removeWhere-map-val-2'.toJString();
        final val2WeakRef = makeWeakRef(val2, arena);
        final jmap = {key1: val1, key2: val2}.toJMap()..releasedBy(arena);
        key1.release();
        val1.release();
        key2.release();
        val2.release();

        jmap
            .asDart()
            .removeWhere((k, v) => k.toDartString() == 'removeWhere-map-key-2');
        expect(jmap.size(), 1);

        expect(
          isJavaObjectCollected(key2WeakRef),
          isTrue,
          reason: '_JMapAdapter.removeWhere leaked removed key',
        );
        expect(
          isJavaObjectCollected(val2WeakRef),
          isTrue,
          reason: '_JMapAdapter.removeWhere leaked removed value',
        );

        jmap.clear();
        expect(
          isJavaObjectCollected(key1WeakRef),
          isTrue,
          reason: '_JMapAdapter.removeWhere leaked retained key',
        );
        expect(
          isJavaObjectCollected(val1WeakRef),
          isTrue,
          reason: '_JMapAdapter.removeWhere leaked retained value',
        );
      });
    });

    testRunner('toString does not leak keys or values', () {
      using((arena) {
        final key = 'toString-map-key'.toJString();
        final keyWeakRef = makeWeakRef(key, arena);
        final val = 'toString-map-val'.toJString();
        final valWeakRef = makeWeakRef(val, arena);
        final jmap = {key: val}.toJMap()..releasedBy(arena);
        key.release();
        val.release();

        expect(
          jmap.asDart().toString(),
          '{toString-map-key: toString-map-val}',
        );
        jmap.clear();

        expect(
          isJavaObjectCollected(keyWeakRef),
          isTrue,
          reason: '_JMapAdapter.toString leaked key global reference',
        );
        expect(
          isJavaObjectCollected(valWeakRef),
          isTrue,
          reason: '_JMapAdapter.toString leaked value global reference',
        );
      });
    });

    testRunner('keys and values join/toString do not leak', () {
      using((arena) {
        final key = 'kv-str-key'.toJString();
        final keyWeak = makeWeakRef(key, arena);
        final val = 'kv-str-val'.toJString();
        final valWeak = makeWeakRef(val, arena);
        final jmap = {key: val}.toJMap();
        key.release();
        val.release();
        final mapWeak = makeWeakRef(jmap, arena);

        final map = jmap.asDart();
        expect(map.keys.join(', '), 'kv-str-key');
        expect(map.keys.toString(), '(kv-str-key)');
        expect(map.values.join(', '), 'kv-str-val');
        expect(map.values.toString(), '(kv-str-val)');

        jmap.clear();
        jmap.release();
        expect(isJavaObjectCollected(keyWeak), isTrue);
        expect(isJavaObjectCollected(valWeak), isTrue);
        expect(isJavaObjectCollected(mapWeak), isTrue);
      });
    });

    testRunner('updateAll does not leak keys, old values, or on throw', () {
      using((arena) {
        final key1 = 'updateAll-k1'.toJString();
        final key1Weak = makeWeakRef(key1, arena);
        final val1 = 'updateAll-v1'.toJString();
        final val1Weak = makeWeakRef(val1, arena);
        final key2 = 'updateAll-k2'.toJString();
        final key2Weak = makeWeakRef(key2, arena);
        final val2 = 'updateAll-v2'.toJString();
        final val2Weak = makeWeakRef(val2, arena);
        final newVal1 = 'updateAll-new-v1'.toJString();
        final newVal1Weak = makeWeakRef(newVal1, arena);

        final jmap = {key1: val1, key2: val2}.toJMap()..releasedBy(arena);
        key1.release();
        val1.release();
        key2.release();
        val2.release();

        final map = jmap.asDart();
        // Update key1 to newVal1, keep key2 returning the passed-in value ref.
        map.updateAll(
          (k, v) => k.toDartString() == 'updateAll-k1' ? newVal1 : v,
        );
        newVal1.release();

        expect(
          map['updateAll-k1'.toJString()..releasedBy(arena)]
              ?.toDartString(releaseOriginal: true),
          'updateAll-new-v1',
        );
        expect(
          map['updateAll-k2'.toJString()..releasedBy(arena)]
              ?.toDartString(releaseOriginal: true),
          'updateAll-v2',
        );
        expect(isJavaObjectCollected(val1Weak), isTrue);

        // Throwing update releases keys and values cleanly.
        expect(
          () => map.updateAll((k, v) => throw StateError('update fail')),
          throwsStateError,
        );

        jmap.clear();
        expect(isJavaObjectCollected(key1Weak), isTrue);
        expect(isJavaObjectCollected(key2Weak), isTrue);
        expect(isJavaObjectCollected(val2Weak), isTrue);
        expect(isJavaObjectCollected(newVal1Weak), isTrue);
      });
    });

    testRunner('removeWhere does not leak when test throws', () {
      using((arena) {
        final key1 = 'rw-throw-k1'.toJString();
        final key1Weak = makeWeakRef(key1, arena);
        final val1 = 'rw-throw-v1'.toJString();
        final val1Weak = makeWeakRef(val1, arena);
        final key2 = 'rw-throw-k2'.toJString();
        final key2Weak = makeWeakRef(key2, arena);
        final val2 = 'rw-throw-v2'.toJString();
        final val2Weak = makeWeakRef(val2, arena);
        final jmap = {key1: val1, key2: val2}.toJMap()..releasedBy(arena);
        key1.release();
        val1.release();
        key2.release();
        val2.release();

        var calls = 0;
        expect(
          () => jmap.asDart().removeWhere((k, v) {
            if (calls++ == 1) throw StateError('test fail');
            return false;
          }),
          throwsStateError,
        );

        jmap.clear();
        expect(isJavaObjectCollected(key1Weak), isTrue);
        expect(isJavaObjectCollected(val1Weak), isTrue);
        expect(isJavaObjectCollected(key2Weak), isTrue);
        expect(isJavaObjectCollected(val2Weak), isTrue);
      });
    });

    testRunner('nullable toString and keys/values join handle null cleanly',
        () {
      using((arena) {
        final key = 'null-map-key'.toJString();
        final keyWeak = makeWeakRef(key, arena);
        final jmap = <JString?, JString?>{key: null}.toJMap()
          ..releasedBy(arena);
        key.release();

        final map = jmap.asDart();
        expect(map.toString(), '{null-map-key: null}');
        expect(map.keys.join(', '), 'null-map-key');
        expect(map.values.join(', '), 'null');
        expect(map.values.toString(), '(null)');

        jmap.clear();
        expect(map.toString(), '{}');
        expect(isJavaObjectCollected(keyWeak), isTrue);
      });
    });
  });
}
