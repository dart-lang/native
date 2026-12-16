// Copyright (c) 2023, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'package:meta/meta.dart' show internal;

import '../core_bindings.dart';
import '../jobject.dart';

extension JIteratorToAdapter<E extends JObject?> on JIterator<E> {
  /// Wraps this [JIterator] in an adapter that implements an [Iterator].
  ///
  /// The caller retains ownership of this [JIterator] and is still responsible
  /// for releasing it when done.
  Iterator<E> asDart() => JIteratorAdapter<E>(this, releaseOnExhaustion: false);
}

@internal
final class JIteratorAdapter<E extends JObject?> implements Iterator<E> {
  final JIterator<E?> _itr;
  final bool _releaseOnExhaustion;
  E? _current;
  bool _exhausted = false;

  JIteratorAdapter(this._itr, {required bool releaseOnExhaustion})
      : _releaseOnExhaustion = releaseOnExhaustion;

  @override
  E get current => _current as E;

  void _close() {
    _exhausted = true;
    _current = null;
    if (_releaseOnExhaustion) {
      _itr.release();
    }
  }

  @override
  @pragma('vm:prefer-inline')
  bool moveNext() {
    if (_exhausted) {
      return false;
    }
    try {
      if (!_itr.hasNext()) {
        _close();
        return false;
      }
      _current = _itr.next() as E;
      return true;
    } catch (_) {
      _close();
      rethrow;
    }
  }
}
