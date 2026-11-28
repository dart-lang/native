// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

package com.github.dart_lang.jnigen.regressions;

public class R630<T, S> {
  public T value;
  private final S outerOnly;

  public R630(T value, S outerOnly) {
    this.value = value;
    this.outerOnly = outerOnly;
  }

  public <S extends Number> S echoOuter(S value) {
    return value;
  }

  public S getOuterOnly() {
    return outerOnly;
  }

  public <T extends Number> R630(T count, S outerOnly) {
    this.outerOnly = outerOnly;
  }

  public static <T> T identity(T value) {
    return value;
  }

  public interface ShadowIface<T> {
    static <T> T of(T value) {
      return value;
    }

    T get();
  }

  public class Last<S, U> {
    public U marker;

    public class Deep<U> {
      public U value;
    }
  }

  public static class LastChild extends R630<String, Boolean>.Last<Integer, Double> {
    public LastChild(R630<String, Boolean> outer) {
      outer.super();
    }
  }

  public R630<String, Boolean>.Last<Integer, Double> last;

  public R630<String, Boolean>.Last<Integer, Double> echoLast(
      R630<String, Boolean>.Last<Integer, Double> value) {
    return value;
  }

  public R630<String, Boolean>.Last<Integer, Double>.Deep<Long> echoDeep(
      R630<String, Boolean>.Last<Integer, Double>.Deep<Long> value) {
    return value;
  }

  public class Inner<T, U> {
    public T value;
    private final U innerOnly;

    public Inner(T value, U innerOnly) {
      this.value = value;
      this.innerOnly = innerOnly;
    }

    public <S extends Number> Inner(T[] values, S index, U innerOnly) {
      this(values[index.intValue()], innerOnly);
    }

    public <U extends Number> Inner(U number) {
      this(null, null);
    }

    public static <T> T staticEcho(T value) {
      return value;
    }

    public Object getOuterValue() {
      return R630.this.value;
    }

    public <U extends Number> U echoInner(U value) {
      return value;
    }

    public <S extends Number> S echoOuter(S value) {
      return value;
    }

    public U getInnerOnly() {
      return innerOnly;
    }

    public S getOuterOnly() {
      return R630.this.outerOnly;
    }

    public class Deep<S> {
      public final S value;

      public Deep(S value) {
        this.value = value;
      }

      public U getInnerOnly() {
        return Inner.this.innerOnly;
      }

      public Object getOuterOnly() {
        return R630.this.outerOnly;
      }
    }
  }
}
