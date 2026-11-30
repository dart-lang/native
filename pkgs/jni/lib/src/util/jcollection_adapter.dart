// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'package:ffi/ffi.dart';

import '../core_bindings.dart';
import '../jobject.dart';

/// Internal interface implemented by Dart iterable adapters whose iteration
/// yields newly allocated JNI references that must be released by internal
/// consumers.
abstract interface class JIterableAdapter<E extends JObject?>
    implements Iterable<E> {}

/// Internal interface implemented by Dart collection adapters backed by a Java
/// [JCollection], enabling cross-adapter fast paths without materializing
/// intermediate element references in Dart.
abstract interface class JCollectionAdapter<E extends JObject?>
    implements JIterableAdapter<E> {
  R withJCollection<R>(R Function(JCollection<E?> collection) action);
}

/// Copies [end] - [start] elements from [iterable] (skipping [skipCount]) into
/// a target of length [targetLength] via [write], releasing temporary JNI
/// references when [iterable] is a [JIterableAdapter].
///
/// Returns `true` if [iterable] was handled as a [JIterableAdapter], or `false`
/// if the caller should fall back to its default implementation.
bool copyJIterableRange<E extends JObject?>(
  int targetLength,
  int start,
  int end,
  Iterable<E> iterable,
  int skipCount,
  void Function(int index, E element) write,
) {
  if (iterable is! JIterableAdapter<E>) return false;
  RangeError.checkValidRange(start, end, targetLength);
  final rangeLength = end - start;
  if (rangeLength == 0) return true;
  RangeError.checkNotNegative(skipCount, 'skipCount');
  if (iterable case final List<E> list) {
    if (list.length - skipCount < rangeLength) {
      throw StateError('Not enough elements');
    }
    using((arena) {
      final elements = [
        for (var i = 0; i < rangeLength; i++)
          list[skipCount + i]?..releasedBy(arena),
      ];
      for (var i = 0; i < rangeLength; i++) {
        write(start + i, elements[i]);
      }
    });
    return true;
  }
  if (iterable is JCollectionAdapter<E>) {
    iterable.withJCollection((c) {
      using((arena) {
        final itr = c.iterator()!..releasedBy(arena);
        for (var i = 0; i < skipCount; i++) {
          if (!itr.hasNext()) {
            throw StateError('Not enough elements');
          }
          itr.next()?.release();
        }
        final elements = <E>[];
        for (var i = 0; i < rangeLength; i++) {
          if (!itr.hasNext()) {
            throw StateError('Not enough elements');
          }
          elements.add((itr.next() as E)?..releasedBy(arena));
        }
        for (var i = 0; i < rangeLength; i++) {
          write(start + i, elements[i]);
        }
      });
    });
    return true;
  }
  return false;
}

/// Copies all elements from [iterable] into a target of length [targetLength]
/// starting at [index] via [write], releasing temporary JNI references when
/// [iterable] is a [JIterableAdapter].
///
/// Returns `true` if [iterable] was handled as a [JIterableAdapter], or `false`
/// if the caller should fall back to its default implementation.
bool copyJIterableAll<E extends JObject?>(
  int targetLength,
  int index,
  Iterable<E> iterable,
  void Function(int index, E element) write,
) {
  if (iterable is! JIterableAdapter<E>) return false;
  RangeError.checkValueInInterval(index, 0, targetLength, 'index');
  if (iterable is List<E>) {
    return copyJIterableRange(
      targetLength,
      index,
      index + iterable.length,
      iterable,
      0,
      write,
    );
  }
  if (iterable is JCollectionAdapter<E>) {
    iterable.withJCollection((c) {
      RangeError.checkValidRange(index, index + c.size(), targetLength);
      c.iterator()!.use((itr) {
        var i = index;
        while (itr.hasNext()) {
          final element = itr.next() as E;
          try {
            write(i++, element);
          } finally {
            element?.release();
          }
        }
      });
    });
    return true;
  }
  return false;
}

/// Joins elements of [itr] separated by [separator], releasing [itr] and every
/// fetched element reference even if `toString()` throws.
String joinJIterator<E extends JObject?>(
  JIterator<E?> itr, [
  String separator = '',
]) {
  return itr.use((itr) {
    final buffer = StringBuffer();
    var first = true;
    while (itr.hasNext()) {
      if (!first) {
        buffer.write(separator);
      }
      first = false;
      final element = itr.next() as E;
      try {
        buffer.write(element);
      } finally {
        element?.release();
      }
    }
    return buffer.toString();
  });
}

/// Iterates over [iterable], calling [action] on each element and releasing
/// each yielded JNI reference afterwards.
void forEachJIterable<E extends JObject?>(
  JIterableAdapter<E> iterable,
  void Function(E element) action,
) {
  for (final element in iterable) {
    try {
      action(element);
    } finally {
      element?.release();
    }
  }
}

/// Evaluates [test] on each element of [iterable], releasing each yielded JNI
/// reference afterwards, and returns `true` iff [test] returns `true` for all
/// elements.
bool everyJIterable<E extends JObject?>(
  JIterableAdapter<E> iterable,
  bool Function(E element) test,
) {
  for (final element in iterable) {
    try {
      if (!test(element)) return false;
    } finally {
      element?.release();
    }
  }
  return true;
}

Set<E> _collectToSet<E extends JObject?>(
  void Function(void Function(E element) add) iterate,
) {
  final result = <E>{};
  try {
    iterate((element) {
      var added = false;
      try {
        added = result.add(element);
      } finally {
        if (!added) {
          element?.release();
        }
      }
    });
    return result;
  } catch (_) {
    for (final element in result) {
      element?.release();
    }
    rethrow;
  }
}

/// Converts [list] to a Dart [Set], releasing duplicate JNI references and
/// releasing all collected references if an exception is thrown.
Set<E> toSetJList<E extends JObject?>(List<E> list) => _collectToSet<E>((add) {
      for (var i = 0; i < list.length; i++) {
        add(list[i]);
      }
    });

/// Mixin providing leak-free, exception-safe [Iterable] queries for
/// [JCollectionAdapter] implementations.
mixin JCollectionIterableMixin<E extends JObject?>
    implements JCollectionAdapter<E> {
  @override
  E get first => withJCollection(
        (c) => c.iterator()!.use((itr) {
          if (!itr.hasNext()) {
            throw StateError('No element');
          }
          return itr.next() as E;
        }),
      );

  @override
  E get last => withJCollection(
        (c) => c.iterator()!.use((itr) {
          if (!itr.hasNext()) {
            throw StateError('No element');
          }
          var last = itr.next() as E;
          try {
            while (itr.hasNext()) {
              final next = itr.next() as E;
              last?.release();
              last = next;
            }
            return last;
          } catch (_) {
            last?.release();
            rethrow;
          }
        }),
      );

  @override
  E get single => withJCollection(
        (c) => c.iterator()!.use((itr) {
          if (!itr.hasNext()) {
            throw StateError('No element');
          }
          final first = itr.next() as E;
          try {
            if (itr.hasNext()) {
              throw StateError('Too many elements');
            }
            return first;
          } catch (_) {
            first?.release();
            rethrow;
          }
        }),
      );

  @override
  E elementAt(int index) {
    RangeError.checkNotNegative(index, 'index');
    return withJCollection(
      (c) => c.iterator()!.use((itr) {
        var count = 0;
        while (itr.hasNext()) {
          final element = itr.next() as E;
          if (count == index) {
            return element;
          }
          element?.release();
          count++;
        }
        throw RangeError.index(index, this, 'index', null, count);
      }),
    );
  }

  @override
  Set<E> toSet() => withJCollection(
        (c) => c.iterator()!.use(
              (itr) => _collectToSet<E>((add) {
                while (itr.hasNext()) {
                  add(itr.next() as E);
                }
              }),
            ),
      );
}
