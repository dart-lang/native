// Copyright (c) 2023, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:collection';
import 'dart:math';

import 'package:ffi/ffi.dart';

import '../core_bindings.dart';
import '../jobject.dart';
import 'jcollection_adapter.dart';
import 'jiterator.dart';

extension JListToAdapter<E extends JObject?> on JList<E> {
  /// Wraps this [JList] in an adapter that implements a [List].
  ///
  /// This is not a conversion, doesn't create a new list, or change the
  /// elements.
  List<E> asDart() => _JListAdapter<E>(this);
}

final class _JListAdapter<E extends JObject?>
    with ListBase<E>
    implements JCollectionAdapter<E> {
  final JList<E> _jlist;

  _JListAdapter(this._jlist);

  @override
  R withJCollection<R>(R Function(JCollection<E?> collection) action) =>
      action(_jlist);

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
  bool remove(Object? element) =>
      element is E ? _jlist.remove$1(element) : false;

  @override
  void clear() => _jlist.clear();

  @override
  bool contains(Object? element) =>
      element is E ? _jlist.contains(element) : false;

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
    final len = length;
    if (start == null || start >= len) return _jlist.lastIndexOf(element);
    if (start < 0) return -1;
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
    if (iterable is JCollectionAdapter<E>) {
      iterable.withJCollection((c) => _jlist.addAll(index, c));
      return;
    }
    var i = index;
    if (iterable is JIterableAdapter<E>) {
      forEachJIterable(iterable, (element) => _jlist.add$1(i++, element));
      return;
    }
    final elements = iterable is List<E> ? iterable : iterable.toList();
    for (final element in elements) {
      _jlist.add$1(i++, element);
    }
  }

  @override
  void addAll(Iterable<E> iterable) {
    if (iterable is JCollectionAdapter<E>) {
      iterable.withJCollection(_jlist.addAll$1);
      return;
    }
    if (iterable is JIterableAdapter<E>) {
      forEachJIterable(iterable, _jlist.add);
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

  List<E> _readAllElements(Arena arena) {
    final itr = _jlist.iterator()!..releasedBy(arena);
    return [
      for (; itr.hasNext();) (itr.next() as E)?..releasedBy(arena),
    ];
  }

  @override
  void replaceRange(int start, int end, Iterable<E> newContents) {
    RangeError.checkValidRange(start, end, length);
    if (newContents is JCollectionAdapter<E>) {
      newContents.withJCollection((c) => _jlist.addAll(end, c));
      removeRange(start, end);
      return;
    }
    if (newContents is JIterableAdapter<E>) {
      removeRange(start, end);
      insertAll(start, newContents);
      return;
    }
    final elements =
        newContents is List<E> ? newContents : newContents.toList();
    removeRange(start, end);
    insertAll(start, elements);
  }

  @override
  void setRange(int start, int end, Iterable<E> iterable, [int skipCount = 0]) {
    if (copyJIterableRange(
      length,
      start,
      end,
      iterable,
      skipCount,
      (i, element) => _jlist.set(i, element)?.release(),
    )) {
      return;
    }
    super.setRange(start, end, iterable, skipCount);
  }

  @override
  void setAll(int index, Iterable<E> iterable) {
    if (copyJIterableAll(
      length,
      index,
      iterable,
      (i, element) => _jlist.set(i, element)?.release(),
    )) {
      return;
    }
    super.setAll(index, iterable);
  }

  void _permute(void Function(List<E>) f) {
    if (length <= 1) return;
    using((arena) {
      final elements = _readAllElements(arena);
      f(elements);
      for (var i = 0; i < elements.length; i++) {
        _jlist.set(i, elements[i])?.release();
      }
    });
  }

  @override
  void shuffle([Random? random]) => _permute((e) => e.shuffle(random));

  @override
  void sort([int Function(E a, E b)? compare]) =>
      _permute((e) => e.sort(compare));

  void _filter(bool Function(E element) test, bool retainMatching) {
    using((arena) {
      final elements = _readAllElements(arena);
      final retained = <E>[];
      for (final element in elements) {
        final keep = test(element) == retainMatching;
        if (_jlist.size() != elements.length) {
          throw ConcurrentModificationError(this);
        }
        if (keep) {
          retained.add(element);
        }
      }
      if (retained.length != elements.length) {
        _jlist.clear();
        for (final element in retained) {
          _jlist.add(element);
        }
      }
    });
  }

  @override
  void removeWhere(bool Function(E element) test) => _filter(test, false);

  @override
  void retainWhere(bool Function(E element) test) => _filter(test, true);

  @override
  Set<E> toSet() => toSetJList<E>(this);

  @override
  String join([String separator = '']) =>
      joinJIterator(_jlist.iterator()!, separator);

  @override
  String toString() => '[${join(', ')}]';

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
    list.asDart().addAll(this);
    return list;
  }
}
