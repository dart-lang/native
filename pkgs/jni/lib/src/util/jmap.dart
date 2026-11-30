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
  ///
  /// Keys and values passed to callbacks such as [Map.removeWhere],
  /// [Map.updateAll], and [Map.update] (when not returned from the callback)
  /// are borrowed references that are released after the callback or operation
  /// completes. Do not retain them beyond the callback.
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

  void _forEachEntry(void Function(JMap$JEntry<K?, V?> entry) action) {
    _jmap.entrySet()!.use((entrySet) {
      entrySet.iterator()!.use((itr) {
        while (itr.hasNext()) {
          itr.next()!.use(action);
        }
      });
    });
  }

  @override
  V update(K key, V Function(V value) update, {V Function()? ifAbsent}) {
    if (containsKey(key)) {
      final oldValue = _jmap.get(key) as V;
      var returnOldValue = false;
      try {
        final newValue = update(oldValue);
        _jmap.put(key, newValue)?.release();
        returnOldValue = identical(newValue, oldValue);
        return newValue;
      } finally {
        if (!returnOldValue) {
          oldValue?.release();
        }
      }
    }
    if (ifAbsent != null) {
      final newValue = ifAbsent();
      _jmap.put(key, newValue)?.release();
      return newValue;
    }
    throw ArgumentError.value(key, 'key', 'Key not in map.');
  }

  @override
  void removeWhere(bool Function(K key, V value) test) {
    using((arena) {
      final keysToRemove = <K>[];
      _forEachEntry((entry) {
        final key = entry.getKey() as K;
        var shouldRemove = false;
        try {
          final value = entry.getValue() as V;
          try {
            shouldRemove = test(key, value);
          } finally {
            value?.release();
          }
          if (shouldRemove) {
            key?.releasedBy(arena);
            keysToRemove.add(key);
          }
        } finally {
          if (!shouldRemove) {
            key?.release();
          }
        }
      });
      for (final key in keysToRemove) {
        _jmap.remove(key)?.release();
      }
    });
  }

  @override
  void updateAll(V Function(K key, V value) update) {
    using((arena) {
      final updates = <(K, V)>[];
      _forEachEntry((entry) {
        final key = (entry.getKey() as K)?..releasedBy(arena);
        final oldValue = entry.getValue() as V;
        var keepOldValue = false;
        try {
          final newValue = update(key, oldValue);
          if (identical(newValue, oldValue)) {
            oldValue?.releasedBy(arena);
            keepOldValue = true;
          }
          updates.add((key, newValue));
        } finally {
          if (!keepOldValue) {
            oldValue?.release();
          }
        }
      });
      for (final (key, newValue) in updates) {
        _jmap.put(key, newValue)?.release();
      }
    });
  }

  @override
  String toString() {
    final buffer = StringBuffer('{');
    var first = true;
    _forEachEntry((entry) {
      if (!first) {
        buffer.write(', ');
      }
      first = false;
      final key = entry.getKey() as K;
      try {
        final value = entry.getValue() as V;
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
    });
    buffer.write('}');
    return buffer.toString();
  }
}

abstract class _JMapCollectionAdapter<K extends JObject?, V extends JObject?,
    E extends JObject?> with Iterable<E>, JCollectionIterableMixin<E> {
  final JMap<K, V> _jmap;

  _JMapCollectionAdapter(this._jmap);

  @override
  int get length => _jmap.size();

  @override
  bool get isEmpty => _jmap.isEmpty();

  @override
  Iterator<E> get iterator => withJCollection(
        (c) => JIteratorAdapter<E>(c.iterator()!, releaseOnExhaustion: true),
      );

  @override
  String toString() => '(${join(', ')})';
}

final class _JMapKeySetAdapter<K extends JObject?>
    extends _JMapCollectionAdapter<K, JObject?, K> {
  _JMapKeySetAdapter(super._jmap);

  @override
  R withJCollection<R>(R Function(JCollection<K?> collection) action) =>
      _jmap.keySet()!.use(action);

  @override
  bool contains(Object? element) =>
      element is K ? _jmap.containsKey(element) : false;
}

final class _JMapValueCollectionsAdapter<V extends JObject?>
    extends _JMapCollectionAdapter<JObject?, V, V> {
  _JMapValueCollectionsAdapter(super._jmap);

  @override
  R withJCollection<R>(R Function(JCollection<V?> collection) action) =>
      _jmap.values()!.use(action);

  @override
  bool contains(Object? element) =>
      element is V ? _jmap.containsValue(element) : false;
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
