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
}

final class _JMapKeySetAdapter<K extends JObject?> with Iterable<K> {
  final JMap<K, JObject?> _jmap;

  _JMapKeySetAdapter(this._jmap);

  @override
  int get length => _jmap.size();

  @override
  Iterator<K> get iterator =>
      _jmap.keySet()!.use((keys) => JIteratorAdapter<K>(keys.iterator()!));

  @override
  bool contains(Object? element) =>
      element is K ? _jmap.containsKey(element) : false;
}

final class _JMapValueCollectionsAdapter<V extends JObject?> with Iterable<V> {
  final JMap<JObject?, V> _jmap;

  _JMapValueCollectionsAdapter(this._jmap);

  @override
  int get length => _jmap.size();

  @override
  Iterator<V> get iterator =>
      _jmap.values()!.use((values) => JIteratorAdapter<V>(values.iterator()!));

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
