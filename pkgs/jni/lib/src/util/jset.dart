// Copyright (c) 2023, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:collection';

import 'package:ffi/ffi.dart';

import '../core_bindings.dart';
import '../jobject.dart';
import 'jcollection_adapter.dart';
import 'jiterator.dart';

extension JSetToAdapter<E extends JObject?> on JSet<E> {
  /// Wraps this [JSet] in an adapter that implements a [Set].
  ///
  /// This is not a conversion, doesn't create a new set, or change the
  /// elements.
  ///
  /// Elements passed to callbacks such as [Set.removeWhere] and
  /// [Set.retainWhere] are borrowed references that are released after the
  /// callback completes. Do not retain them beyond the callback.
  Set<E> asDart() => _JSetAdapter<E>(this);
}

final class _JSetAdapter<E extends JObject?>
    with SetBase<E>, JCollectionIterableMixin<E> {
  final JSet<E> _jset;

  _JSetAdapter(this._jset);

  @override
  R withJCollection<R>(R Function(JCollection<E?> collection) action) =>
      action(_jset);

  @override
  int get length => _jset.size();

  @override
  bool contains(Object? element) =>
      element is E ? _jset.contains(element) : false;

  @override
  bool containsAll(Iterable<Object?> other) {
    if (other is JCollectionAdapter) {
      return other.withJCollection(_jset.containsAll);
    }
    if (other is JIterableAdapter) {
      return everyJIterable(other, contains);
    }
    return super.containsAll(other);
  }

  @override
  E? lookup(Object? element) => throw UnsupportedError(
        "Java's Set class has no equivalent of Dart's Set.lookup method.",
      );

  @override
  Iterator<E> get iterator =>
      JIteratorAdapter<E>(_jset.iterator()!, releaseOnExhaustion: true);

  @override
  bool add(E value) => _jset.add(value);

  @override
  void addAll(Iterable<E> elements) {
    if (elements is JCollectionAdapter<E>) {
      elements.withJCollection(_jset.addAll);
      return;
    }
    if (elements is JIterableAdapter<E>) {
      forEachJIterable(elements, _jset.add);
      return;
    }
    super.addAll(elements);
  }

  @override
  bool remove(Object? value) => value is E ? _jset.remove(value) : false;

  @override
  void removeAll(Iterable<Object?> elements) {
    if (elements is JCollectionAdapter) {
      elements.withJCollection(_jset.removeAll);
      return;
    }
    if (elements is JIterableAdapter) {
      forEachJIterable(elements, remove);
      return;
    }
    super.removeAll(elements);
  }

  @override
  void retainAll(Iterable<Object?> elements) {
    if (elements is JCollectionAdapter) {
      elements.withJCollection(_jset.retainAll);
      return;
    }
    removeWhere((element) => !elements.contains(element));
  }

  @override
  void removeWhere(bool Function(E element) test) {
    using((arena) {
      final toRemove = <E>[];
      _jset.iterator()!.use((itr) {
        while (itr.hasNext()) {
          final element = itr.next() as E;
          var shouldRemove = false;
          try {
            shouldRemove = test(element);
            if (shouldRemove) {
              element?.releasedBy(arena);
              toRemove.add(element);
            }
          } finally {
            if (!shouldRemove) {
              element?.release();
            }
          }
        }
      });
      for (final element in toRemove) {
        _jset.remove(element);
      }
    });
  }

  @override
  void retainWhere(bool Function(E element) test) =>
      removeWhere((element) => !test(element));

  static void _addAllFromJCollection<E extends JObject?>(
    Set<E> target,
    JCollection<E?> collection,
  ) {
    using((arena) {
      final itr = collection.iterator()!..releasedBy(arena);
      while (itr.hasNext()) {
        final element = itr.next() as E;
        var added = false;
        try {
          added = target.add(element);
        } finally {
          if (!added) {
            element?.release();
          }
        }
      }
    });
  }

  @override
  Set<E> union(Set<E> other) {
    final result = <E>{};
    int? ownedCount;
    try {
      _addAllFromJCollection(result, _jset);
      if (other case final JCollectionAdapter<E> adapter) {
        adapter.withJCollection((c) => _addAllFromJCollection(result, c));
      } else {
        ownedCount = result.length;
        result.addAll(other);
      }
      return result;
    } catch (_) {
      final toRelease = ownedCount == null ? result : result.take(ownedCount);
      for (final element in toRelease) {
        element?.release();
      }
      rethrow;
    }
  }

  Set<E> _filterToSet(bool Function(E element) predicate) {
    final result = <E>{};
    using((arena) {
      final itr = _jset.iterator()!..releasedBy(arena);
      try {
        while (itr.hasNext()) {
          final element = itr.next() as E;
          var kept = false;
          try {
            kept = predicate(element) && result.add(element);
          } finally {
            if (!kept) {
              element?.release();
            }
          }
        }
      } catch (_) {
        for (final element in result) {
          element?.release();
        }
        rethrow;
      }
    });
    return result;
  }

  @override
  Set<E> intersection(Set<Object?> other) => _filterToSet(other.contains);

  @override
  Set<E> difference(Set<Object?> other) =>
      _filterToSet((element) => !other.contains(element));

  @override
  String toString() => '{${join(', ')}}';

  @override
  void clear() => _jset.clear();
}

extension ToJavaSet<E extends JObject?> on Iterable<E> {
  JSet<E> toJSet() {
    // TODO(https://github.com/dart-lang/native/issues/2012): Remove this as
    // hack.
    final set = (JHashSet() as JObject) as JSet<E>;
    set.asDart().addAll(this);
    return set;
  }
}
