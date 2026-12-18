// Copyright (c) 2022, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:collection';
import 'dart:ffi';
import 'dart:typed_data';

import 'package:collection/collection.dart';
import 'package:ffi/ffi.dart';

import 'jni.dart';
import 'jobject.dart';
import 'jreference.dart';
import 'types.dart';

part 'primitive_jarrays.dart';

final class _$JArray$Type$<E extends JObject?> extends JType<JArray<E>> {
  _$JArray$Type$(JType<E> elementType)
      : signature = '[${elementType.signature}';

  @override
  final String signature;
}

extension type JArray<E extends JObject?>._(JObject _$this) implements JObject {
  /// The type which includes information such as the signature of this class.
  static JType<JArray<$E>> type<$E extends JObject?>(JType<$E> innerType) =>
      _$JArray$Type$<$E>(innerType);

  /// Creates a [JArray] of the given length from the given [elementType].
  ///
  /// The [length] must be a non-negative integer.
  static JArray<$E?> withLength<$E extends JObject?>(
      JType<$E> elementType, int length) {
    RangeError.checkNotNegative(length);
    return _newArray<$E>(elementType.jClass, length);
  }

  static JArray<$E> _newArray<$E extends JObject?>(JClass jClass, int length,
      [$E? fill]) {
    final classRef = jClass.reference;
    try {
      final fillRef = fill?.reference ?? jNullReference;
      return JObject.fromReference(
        JGlobalReference(Jni.env.NewObjectArray(
          length,
          classRef.pointer,
          fillRef.pointer,
        )),
      ) as JArray<$E>;
    } finally {
      classRef.release();
    }
  }

  /// Creates a [JArray] of the given length with [fill] at each position.
  ///
  /// The [length] must be a non-negative integer.
  static JArray<$E> filled<$E extends JObject>(int length, $E fill,
      {JType<$E>? elementType}) {
    RangeError.checkNotNegative(length);
    final jClass = elementType == null ? fill.jClass : elementType.jClass;
    return _newArray<$E>(jClass, length, fill);
  }

  /// Creates a [JArray] from [elements].
  static JArray<$E> of<$E extends JObject?>(
      JType<$E> elementType, Iterable<$E> elements) {
    final list = elements is List<$E> ? elements : elements.toList();
    final array = _newArray<$E>(elementType.jClass, list.length);
    try {
      array.setRange(0, list.length, list);
      return array;
    } catch (_) {
      array.release();
      rethrow;
    }
  }

  /// The number of elements in this array.
  int get length => Jni.env.GetArrayLength(reference.pointer);

  E _elementAt(int index) {
    RangeError.checkValueInInterval(index, 0, length - 1);
    final pointer = Jni.env.GetObjectArrayElement(reference.pointer, index);
    if (pointer == nullptr) {
      return null as E;
    }
    return JObject.fromReference(JGlobalReference(pointer)) as E;
  }

  E operator [](int index) {
    return _elementAt(index);
  }

  void operator []=(int index, E value) {
    RangeError.checkValueInInterval(index, 0, length - 1);
    final valueRef = value?.reference ?? jNullReference;
    Jni.env.SetObjectArrayElement(reference.pointer, index, valueRef.pointer);
  }

  /// Copies the elements of [iterable], skipping [skipCount] elements first,
  /// into this array in the range [start] to [end].
  void setRange(int start, int end, Iterable<E> iterable, [int skipCount = 0]) {
    RangeError.checkValidRange(start, end, length);
    final rangeLength = end - start;
    if (rangeLength == 0) return;
    RangeError.checkNotNegative(skipCount, 'skipCount');

    if (iterable is _JArrayListView<E>) {
      final source = iterable._jarray;
      if (source.length - skipCount < rangeLength) {
        throw StateError('Too few elements');
      }
      final backwards = skipCount < start;
      for (var i = 0; i < rangeLength; i++) {
        final offset = backwards ? rangeLength - 1 - i : i;
        final element = source[skipCount + offset];
        try {
          this[start + offset] = element;
        } finally {
          element?.release();
        }
      }
    } else if (iterable is List<E>) {
      if (iterable.length - skipCount < rangeLength) {
        throw StateError('Too few elements');
      }
      for (var i = 0; i < rangeLength; i++) {
        this[start + i] = iterable[skipCount + i];
      }
    } else {
      final elements =
          iterable.skip(skipCount).take(rangeLength).toList(growable: false);
      if (elements.length < rangeLength) {
        throw StateError('Too few elements');
      }
      for (var i = 0; i < rangeLength; i++) {
        this[start + i] = elements[i];
      }
    }
  }
}

final class _JArrayListView<E extends JObject?>
    with ListMixin<E>, NonGrowableListMixin<E> {
  final JArray<E> _jarray;

  _JArrayListView(this._jarray);

  @override
  int get length => _jarray.length;

  @override
  E operator [](int index) {
    return _jarray[index];
  }

  @override
  void operator []=(int index, E value) {
    _jarray[index] = value;
  }

  @override
  void setRange(int start, int end, Iterable<E> iterable, [int skipCount = 0]) {
    _jarray.setRange(start, end, iterable, skipCount);
  }
}

extension JArrayToList<E extends JObject?> on JArray<E> {
  /// Returns a [List] view into this array.
  ///
  /// Any changes to this list will reflect in the original array as well.
  List<E> asDart() => _JArrayListView<E>(this);
}

void _allocate<T extends NativeType>(
  int byteCount,
  void Function(Pointer<T> ptr) use,
) {
  using((arena) {
    final ptr = arena.allocate<T>(byteCount);
    use(ptr);
  }, malloc);
}

extension on Allocator {
  Pointer<NativeFinalizerFunction>? get _nativeFree {
    return switch (this) {
      malloc => malloc.nativeFree,
      calloc => calloc.nativeFree,
      _ => null,
    };
  }
}
