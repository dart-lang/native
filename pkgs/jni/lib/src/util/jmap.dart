// Copyright (c) 2023, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:collection';

import '../core_bindings.dart';
import '../jobject.dart';
import 'jiterator.dart';

extension JMapToAdapter<K extends JObject?, V extends JObject?> on JMap<K, V> {
  /// Wraps this [JMap] in an adapter that implements a mutable [Map].
  ///
  /// This is not a conversion, doesn't create a new map, or change the
  /// elements.
  Map<K, V> asDart() => _JMapAdapter<K, V>(this);
}

final class _JMapAdapter<K extends JObject?, V extends JObject?>
    with MapBase<K, V> {
  final JMap<K, V> _jmap;

  _JMapAdapter(this._jmap);

  @override
  int get length => _jmap.size();

  @override
  V? operator [](Object? key) => key is K ? _jmap.get(key) : null;

  @override
  void operator []=(K key, V value) => _jmap.put(key, value)?.release();

  @override
  Iterable<K> get keys => _JMapCollectionAdapter<K>(
        _jmap,
        () => _jmap.keySet()!,
        _jmap.containsKey,
      );

  @override
  Iterable<V> get values => _JMapCollectionAdapter<V>(
        _jmap,
        () => _jmap.values()!,
        _jmap.containsValue,
      );

  @override
  bool containsKey(Object? key) => key is K && _jmap.containsKey(key);

  @override
  bool containsValue(Object? value) => value is V && _jmap.containsValue(value);

  @override
  void addAll(Map<K, V> other) {
    if (other is _JMapAdapter<K, V>) {
      _jmap.putAll(other._jmap);
      return;
    }
    super.addAll(other);
  }

  @override
  void clear() => _jmap.clear();

  @override
  V? remove(Object? key) => key is K ? _jmap.remove(key) : null;

  @override
  void forEach(void Function(K key, V value) action) {
    _jmap.entrySet()!.use((entrySet) {
      entrySet.iterator()!.use((itr) {
        while (itr.hasNext()) {
          itr.next()!.use((entry) {
            final key = entry.getKey() as K;
            final V value;
            try {
              value = entry.getValue() as V;
            } catch (_) {
              key?.release();
              rethrow;
            }
            action(key, value);
          });
        }
      });
    });
  }

  @override
  Map<K2, V2> map<K2, V2>(MapEntry<K2, V2> Function(K key, V value) convert) {
    final result = <K2, V2>{};
    forEach((key, value) {
      final entry = convert(key, value);
      result[entry.key] = entry.value;
    });
    return result;
  }
}

final class _JMapCollectionAdapter<E extends JObject?> with Iterable<E> {
  final JMap<JObject?, JObject?> _jmap;
  final JCollection<E?> Function() _getCollection;
  final bool Function(E element) _contains;

  _JMapCollectionAdapter(this._jmap, this._getCollection, this._contains);

  @override
  int get length => _jmap.size();

  @override
  bool get isEmpty => _jmap.isEmpty();

  @override
  Iterator<E> get iterator => _getCollection().use(
        (c) => JIteratorAdapter<E>(c.iterator()!, releaseOnExhaustion: true),
      );

  @override
  bool contains(Object? element) => element is E && _contains(element);
}

extension ToJavaMap<K extends JObject?, V extends JObject?> on Map<K, V> {
  JMap<K, V> toJMap() {
    // TODO(https://github.com/dart-lang/native/issues/2012): Remove this as
    // hack.
    final map = (JHashMap() as JObject) as JMap<K, V>;
    try {
      map.asDart().addAll(this);
      return map;
    } catch (_) {
      map.release();
      rethrow;
    }
  }
}
