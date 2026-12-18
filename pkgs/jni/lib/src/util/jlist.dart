// Copyright (c) 2023, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:collection';

import '../core_bindings.dart';
import '../jobject.dart';
import 'jiterator.dart';

extension JListToAdapter<E extends JObject?> on JList<E> {
  /// Wraps this [JList] in an adapter that implements a [List].
  ///
  /// This is not a conversion, doesn't create a new list, or change the
  /// elements.
  List<E> asDart() => _JListAdapter<E>(this);
}

final class _JListAdapter<E extends JObject?> with ListBase<E> {
  final JList<E> _jlist;

  _JListAdapter(this._jlist);

  @override
  int get length => _jlist.size();

  @override
  set length(int newLength) {
    RangeError.checkNotNegative(newLength);
    final currentLength = length;
    if (newLength < currentLength) {
      removeRange(newLength, currentLength);
    } else {
      for (var i = currentLength; i < newLength; i++) {
        add(null as E);
      }
    }
  }

  @override
  E removeAt(int index) {
    RangeError.checkValidIndex(index, this);
    return _jlist.remove(index) as E;
  }

  @override
  bool remove(Object? element) => element is E && _jlist.remove$1(element);

  @override
  void clear() => _jlist.clear();

  @override
  bool contains(Object? element) => element is E && _jlist.contains(element);

  @override
  int indexOf(Object? element, [int start = 0]) {
    if (element is! E) return -1;
    if (start <= 0) return _jlist.indexOf(element);
    final len = length;
    if (start >= len) return -1;
    return _jlist.subList(start, len)!.use((sub) {
      final index = sub.indexOf(element);
      return index == -1 ? -1 : index + start;
    });
  }

  @override
  int lastIndexOf(Object? element, [int? start]) {
    if (element is! E) return -1;
    if (start != null && start < 0) return -1;
    final len = length;
    if (start == null || start >= len - 1) return _jlist.lastIndexOf(element);
    return _jlist.subList(0, start + 1)!.use((sub) => sub.lastIndexOf(element));
  }

  @override
  void insert(int index, E element) {
    RangeError.checkValueInInterval(index, 0, length, 'index');
    _jlist.add$1(index, element);
  }

  @override
  void insertAll(int index, Iterable<E> iterable) {
    RangeError.checkValueInInterval(index, 0, length, 'index');
    if (iterable is _JListAdapter<E>) {
      _jlist.addAll(index, iterable._jlist);
      return;
    }
    iterable.toJList().use((tmp) => _jlist.addAll(index, tmp));
  }

  @override
  void addAll(Iterable<E> iterable) {
    if (iterable is _JListAdapter<E>) {
      _jlist.addAll$1(iterable._jlist);
      return;
    }
    super.addAll(iterable);
  }

  @override
  void removeRange(int start, int end) {
    RangeError.checkValidRange(start, end, length);
    if (start == end) return;
    _jlist.subList(start, end)!.use((sub) => sub.clear());
  }

  @override
  String toString() => _jlist.toString();

  @override
  Iterator<E> get iterator =>
      JIteratorAdapter<E>(_jlist.iterator()!, releaseOnExhaustion: true);

  @override
  E operator [](int index) {
    RangeError.checkValidIndex(index, this);
    return _jlist.get(index) as E;
  }

  @override
  void operator []=(int index, E value) {
    RangeError.checkValidIndex(index, this);
    _jlist.set(index, value)?.release();
  }

  @override
  void add(E value) => _jlist.add(value);
}

extension ToJavaList<E extends JObject?> on Iterable<E> {
  JList<E> toJList() {
    // TODO(https://github.com/dart-lang/native/issues/2012): Remove this as
    // hack.
    final list = (JArrayList() as JObject) as JList<E>;
    try {
      list.asDart().addAll(this);
      return list;
    } catch (_) {
      list.release();
      rethrow;
    }
  }
}
