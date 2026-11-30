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
