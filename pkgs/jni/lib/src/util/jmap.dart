// Copyright (c) 2023, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:collection';

import 'package:ffi/ffi.dart';

import '../core_bindings.dart';
import '../jobject.dart';
import 'jcollection_adapter.dart';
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
  bool get isEmpty => _jmap.isEmpty();

  @override
  V? operator [](Object? key) => key is K ? _jmap.get(key) : null;

  @override
  void operator []=(K key, V value) => _jmap.put(key, value)?.release();

  @override
  Iterable<K> get keys => _JMapKeySetAdapter<K>(_jmap);

  @override
  Iterable<V> get values => _JMapValueCollectionsAdapter<V>(_jmap);

  @override
  bool containsKey(Object? key) => key is K ? _jmap.containsKey(key) : false;

  @override
  bool containsValue(Object? value) =>
      value is V ? _jmap.containsValue(value) : false;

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
  void removeWhere(bool Function(K key, V value) test) {
    using((arena) {
      final keySet = _jmap.keySet()!..releasedBy(arena);
      final itr = keySet.iterator()!..releasedBy(arena);
      final keysToRemove = <K>[];
      while (itr.hasNext()) {
        final key = (itr.next() as K)?..releasedBy(arena);
        final value = (_jmap.get(key) as V)?..releasedBy(arena);
        if (test(key, value)) {
          keysToRemove.add(key);
        }
      }
      for (final key in keysToRemove) {
        _jmap.remove(key)?.release();
      }
    });
  }

  @override
  void updateAll(V Function(K key, V value) update) {
    using((arena) {
      final keySet = _jmap.keySet()!..releasedBy(arena);
      final itr = keySet.iterator()!..releasedBy(arena);
      while (itr.hasNext()) {
        final key = itr.next() as K;
        try {
          final value = _jmap.get(key) as V;
          try {
            final newValue = update(key, value);
            _jmap.put(key, newValue)?.release();
          } finally {
            value?.release();
          }
        } finally {
          key?.release();
        }
      }
    });
  }

  @override
  String toString() {
    return using((arena) {
      final buffer = StringBuffer('{');
      final keySet = _jmap.keySet()!..releasedBy(arena);
      final itr = keySet.iterator()!..releasedBy(arena);
      var first = true;
      while (itr.hasNext()) {
        if (!first) {
          buffer.write(', ');
        }
        first = false;
        final key = itr.next() as K;
        try {
          final value = _jmap.get(key) as V;
          try {
            buffer
              ..write(key)
              ..write(': ')
              ..write(value);
          } finally {
            value?.release();
          }
        } finally {
          key?.release();
        }
      }
      buffer.write('}');
      return buffer.toString();
    });
  }
}

final class _JMapKeySetAdapter<K extends JObject?>
    with Iterable<K>
    implements JCollectionAdapter<K> {
  final JMap<K, JObject?> _jmap;

  _JMapKeySetAdapter(this._jmap);

  @override
  R withJCollection<R>(R Function(JCollection<K?> collection) action) =>
      _jmap.keySet()!.use(action);

  @override
  int get length => _jmap.size();

  @override
  bool get isEmpty => _jmap.isEmpty();

  @override
  Iterator<K> get iterator => _jmap.keySet()!.use(
        (keys) =>
            JIteratorAdapter<K>(keys.iterator()!, releaseOnExhaustion: true),
      );

  @override
  bool contains(Object? element) =>
      element is K ? _jmap.containsKey(element) : false;

  @override
  String join([String separator = '']) =>
      withJCollection((c) => joinJIterator(c.iterator()!, separator));

  @override
  String toString() => '(${join(', ')})';
}

final class _JMapValueCollectionsAdapter<V extends JObject?>
    with Iterable<V>
    implements JCollectionAdapter<V> {
  final JMap<JObject?, V> _jmap;

  _JMapValueCollectionsAdapter(this._jmap);

  @override
  R withJCollection<R>(R Function(JCollection<V?> collection) action) =>
      _jmap.values()!.use(action);

  @override
  int get length => _jmap.size();

  @override
  bool get isEmpty => _jmap.isEmpty();

  @override
  Iterator<V> get iterator => _jmap.values()!.use(
        (values) =>
            JIteratorAdapter<V>(values.iterator()!, releaseOnExhaustion: true),
      );

  @override
  bool contains(Object? element) =>
      element is V ? _jmap.containsValue(element) : false;

  @override
  String join([String separator = '']) =>
      withJCollection((c) => joinJIterator(c.iterator()!, separator));

  @override
  String toString() => '(${join(', ')})';
}

extension ToJavaMap<K extends JObject?, V extends JObject?> on Map<K, V> {
  JMap<K, V> toJMap() {
    // TODO(https://github.com/dart-lang/native/issues/2012): Remove this as
    // hack.
    final map = (JHashMap() as JObject) as JMap<K, V>;
    map.asDart().addAll(this);
    return map;
  }
}
