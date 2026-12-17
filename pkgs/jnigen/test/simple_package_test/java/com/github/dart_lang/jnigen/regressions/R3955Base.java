// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

package com.github.dart_lang.jnigen.regressions;

// Regression test for https://github.com/dart-lang/native/issues/3955.
public interface R3955Base<T> {
  public int take(R3955Base<? super T> other);

  public int takeAll(R3955Base<? extends T>[] others);
}
