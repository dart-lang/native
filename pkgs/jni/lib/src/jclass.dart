// Copyright (c) 2024, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

part of 'types.dart';

/// A high level wrapper over a JNI class reference.
///
/// JClasses are objects of type `java.lang.Class`.
class JClass extends JObject {
  /// Constructs a [JClass] with the underlying [reference].
  JClass.fromReference(super.reference) : super.fromReference();

  /// Returns the [JClass] associated with the class or interface with the
  /// given compile-time constant [name].
  ///
  /// Recorded for automatic ProGuard/R8 keep-rule generation as a class-only
  /// keep (`-keep class <name>`). Member IDs looked up via [JClassMemberIds]
  /// record each individual member separately so unused members can be
  /// tree-shaken by R8.
  ///
  /// For genuinely dynamic class names computed at runtime, use
  /// [forNameDynamic] and add manual ProGuard/R8 keep rules.
  @RecordUse()
  @pragma('vm:prefer-inline')
  static JClass forName(@mustBeConst String name) => forNameDynamic(name);

  /// Returns the [JClass] associated with a dynamically computed [name]
  /// without recording it for automatic ProGuard/R8 keep-rule generation.
  ///
  /// Callers targeting minified Android release builds must supply manual
  /// ProGuard/R8 keep rules for any non-platform class looked up with this
  /// method.
  static JClass forNameDynamic(String name) =>
      JClass.fromReference(JGlobalReference(Jni.findClassDynamic(name)));

  /// Looks up a constructor ID with a dynamically computed [signature] without
  /// recording it for automatic ProGuard/R8 keep-rule generation.
  ///
  /// Prefer [JClassMemberIds.constructorId] with compile-time constants.
  JConstructorId constructorIdDynamic(String signature) {
    return JConstructorId._(this, signature);
  }

  /// Looks up an instance method ID with dynamically computed [name] or
  /// [signature] without recording it for automatic ProGuard/R8 keep-rule
  /// generation.
  ///
  /// Prefer [JClassMemberIds.instanceMethodId] with compile-time constants.
  JInstanceMethodId instanceMethodIdDynamic(String name, String signature) {
    return JInstanceMethodId._(this, name, signature);
  }

  /// Looks up a static method ID with dynamically computed [name] or
  /// [signature] without recording it for automatic ProGuard/R8 keep-rule
  /// generation.
  ///
  /// Prefer [JClassMemberIds.staticMethodId] with compile-time constants.
  JStaticMethodId staticMethodIdDynamic(String name, String signature) {
    return JStaticMethodId._(this, name, signature);
  }

  /// Looks up an instance field ID with dynamically computed [name] or
  /// [signature] without recording it for automatic ProGuard/R8 keep-rule
  /// generation.
  ///
  /// Prefer [JClassMemberIds.instanceFieldId] with compile-time constants.
  JInstanceFieldId instanceFieldIdDynamic(String name, String signature) {
    return JInstanceFieldId._(this, name, signature);
  }

  /// Looks up a static field ID with dynamically computed [name] or
  /// [signature] without recording it for automatic ProGuard/R8 keep-rule
  /// generation.
  ///
  /// Prefer [JClassMemberIds.staticFieldId] with compile-time constants.
  JStaticFieldId staticFieldIdDynamic(String name, String signature) {
    return JStaticFieldId._(this, name, signature);
  }

  static const JType<JClass> type = $JClass$Type$();
}

/// Recorded member-ID lookups on [JClass].
///
/// Defined as an extension because `@RecordUse()` cannot be placed on class
/// instance methods. All parameters must be compile-time constants so
/// `package:jni`'s link hook can emit exact per-member ProGuard/R8 keep rules.
///
/// Pass the declaring internal JNI class name (for example
/// `r'com/example/Foo'`) as `className`. For dynamically computed lookups, use
/// the `*Dynamic` methods on [JClass] and supply manual ProGuard/R8 rules.
extension JClassMemberIds on JClass {
  /// Looks up a constructor ID declared on [className] with [signature].
  @RecordUse()
  @pragma('vm:prefer-inline')
  JConstructorId constructorId(
    @mustBeConst String className,
    @mustBeConst String signature,
  ) {
    final id = JConstructorId._(this, signature);
    assert(
      _debugCheckClassHasMember(
        this,
        className,
        (expectedPtr, arena) => Jni.env.GetMethodID(
          expectedPtr,
          '<init>'.toNativeChars(arena),
          signature.toNativeChars(arena),
        ),
      ),
      'className "$className" does not declare/inherit constructor '
      '"<init>$signature" or is not assignable from receiver JClass.',
    );
    return id;
  }

  /// Looks up an instance method ID declared on [className] with [name] and
  /// [signature].
  @RecordUse()
  @pragma('vm:prefer-inline')
  JInstanceMethodId instanceMethodId(
    @mustBeConst String className,
    @mustBeConst String name,
    @mustBeConst String signature,
  ) {
    final id = JInstanceMethodId._(this, name, signature);
    assert(
      _debugCheckClassHasMember(
        this,
        className,
        (expectedPtr, arena) => Jni.env.GetMethodID(
          expectedPtr,
          name.toNativeChars(arena),
          signature.toNativeChars(arena),
        ),
      ),
      'className "$className" does not declare/inherit instance method '
      '"$name$signature" or is not assignable from receiver JClass.',
    );
    return id;
  }

  /// Looks up a static method ID declared on [className] with [name] and
  /// [signature].
  @RecordUse()
  @pragma('vm:prefer-inline')
  JStaticMethodId staticMethodId(
    @mustBeConst String className,
    @mustBeConst String name,
    @mustBeConst String signature,
  ) {
    final id = JStaticMethodId._(this, name, signature);
    assert(
      _debugCheckClassHasMember(
        this,
        className,
        (expectedPtr, arena) => Jni.env.GetStaticMethodID(
          expectedPtr,
          name.toNativeChars(arena),
          signature.toNativeChars(arena),
        ),
      ),
      'className "$className" does not declare/inherit static method '
      '"$name$signature" or is not assignable from receiver JClass.',
    );
    return id;
  }

  /// Looks up an instance field ID declared on [className] with [name] and
  /// [signature].
  @RecordUse()
  @pragma('vm:prefer-inline')
  JInstanceFieldId instanceFieldId(
    @mustBeConst String className,
    @mustBeConst String name,
    @mustBeConst String signature,
  ) {
    final id = JInstanceFieldId._(this, name, signature);
    assert(
      _debugCheckClassHasMember(
        this,
        className,
        (expectedPtr, arena) => Jni.env.GetFieldID(
          expectedPtr,
          name.toNativeChars(arena),
          signature.toNativeChars(arena),
        ),
      ),
      'className "$className" does not declare/inherit instance field '
      '"$name:$signature" or is not assignable from receiver JClass.',
    );
    return id;
  }

  /// Looks up a static field ID declared on [className] with [name] and
  /// [signature].
  @RecordUse()
  @pragma('vm:prefer-inline')
  JStaticFieldId staticFieldId(
    @mustBeConst String className,
    @mustBeConst String name,
    @mustBeConst String signature,
  ) {
    final id = JStaticFieldId._(this, name, signature);
    assert(
      _debugCheckClassHasMember(
        this,
        className,
        (expectedPtr, arena) => Jni.env.GetStaticFieldID(
          expectedPtr,
          name.toNativeChars(arena),
          signature.toNativeChars(arena),
        ),
      ),
      'className "$className" does not declare/inherit static field '
      '"$name:$signature" or is not assignable from receiver JClass.',
    );
    return id;
  }
}

bool _debugCheckClassHasMember(
  JClass jClass,
  String className,
  Pointer<NativeType> Function(JClassPtr expectedPtr, Arena arena) lookup,
) {
  final JClassPtr expectedPtr;
  try {
    expectedPtr = Jni.findClassDynamic(className);
  } on JThrowable catch (e) {
    e.release();
    return false;
  }
  try {
    if (!Jni.env.IsAssignableFrom(jClass.reference.pointer, expectedPtr)) {
      return false;
    }
    return using((arena) {
      try {
        final memberPtr = lookup(expectedPtr, arena);
        if (memberPtr == nullptr) {
          Jni.env.ExceptionClear();
          return false;
        }
        return true;
      } on JThrowable catch (e) {
        e.release();
        return false;
      }
    });
  } finally {
    Jni.env.DeleteGlobalRef(expectedPtr);
  }
}

final class $JClass$Type$ extends JType<JClass> {
  @internal
  const $JClass$Type$();

  @override
  String get signature => r'Ljava/lang/Class;';

  @override
  JClass get jClass => JClass.forName(r'java/lang/Class');
}

/// A thin wrapper over a [JFieldIDPtr] of an instance field.
extension type JInstanceFieldId._fromPointer(JFieldIDPtr pointer) {
  JInstanceFieldId._(JClass jClass, String name, String signature)
    : pointer = using((arena) {
        final jClassRef = jClass.reference;
        final ptr = Jni.env.GetFieldID(
          jClassRef.pointer,
          name.toNativeChars(arena),
          signature.toNativeChars(arena),
        );
        if (ptr == nullptr) {
          throw NoSuchMethodError(name);
        }
        return ptr;
      });

  DartT get<JavaT, DartT>(JObject object, JAccessible<JavaT, DartT> type) {
    final objectRef = object.reference;
    return type._instanceGet(objectRef.nonNullPointer, pointer);
  }

  DartT? getNullable<JavaT, DartT>(
    JObject object,
    JAccessible<JavaT, DartT> type,
  ) {
    final objectRef = object.reference;
    return type._instanceGetNullable(objectRef.nonNullPointer, pointer);
  }

  void set<JavaT, DartT>(
    JObject object,
    JAccessible<JavaT, DartT> type,
    DartT value,
  ) {
    final objectRef = object.reference;
    type._instanceSet(objectRef.nonNullPointer, pointer, value);
  }
}

/// A thin wrapper over a [JFieldIDPtr] of a static field.
extension type JStaticFieldId._fromPointer(JFieldIDPtr pointer) {
  JStaticFieldId._(JClass jClass, String name, String signature)
    : pointer = using((arena) {
        final jClassRef = jClass.reference;
        final ptr = Jni.env.GetStaticFieldID(
          jClassRef.nonNullPointer,
          name.toNativeChars(arena),
          signature.toNativeChars(arena),
        );
        if (ptr == nullptr) {
          throw NoSuchMethodError(name);
        }
        return ptr;
      });

  DartT get<JavaT, DartT>(JClass jClass, JAccessible<JavaT, DartT> type) {
    final jClassRef = jClass.reference;
    return type._staticGet(jClassRef.nonNullPointer, pointer);
  }

  DartT? getNullable<JavaT, DartT>(
    JClass jClass,
    JAccessible<JavaT, DartT> type,
  ) {
    final jClassRef = jClass.reference;
    return type._staticGetNullable(jClassRef.nonNullPointer, pointer);
  }

  void set<JavaT, DartT>(
    JObject object,
    JAccessible<JavaT, DartT> type,
    DartT value,
  ) {
    final objectRef = object.reference;
    type._staticSet(objectRef.nonNullPointer, pointer, value);
  }
}

/// A thin wrapper over a [JMethodIDPtr] of an instance method.
class JInstanceMethodId {
  JMethodIDPtr pointer;

  JInstanceMethodId._(JClass jClass, String name, String signature)
    : pointer = using((arena) {
        final jClassRef = jClass.reference;
        final ptr = Jni.env.GetMethodID(
          jClassRef.pointer,
          name.toNativeChars(arena),
          signature.toNativeChars(arena),
        );
        if (ptr == nullptr) {
          throw NoSuchMethodError(name);
        }
        return ptr;
      });

  /// Calls the instance method on [object] with the given arguments.
  DartT call<JavaT, DartT>(
    JObject object,
    JCallable<JavaT, DartT> returnType,
    List<dynamic> args,
  ) {
    return using((arena) {
      final objectRef = object.reference;
      return returnType._instanceCall(
        objectRef.pointer,
        pointer,
        toJValues(args, allocator: arena),
      );
    });
  }

  /// Calls the instance method on [object] with the given arguments.
  DartT? callNullable<JavaT, DartT>(
    JObject object,
    JCallable<JavaT, DartT> returnType,
    List<dynamic> args,
  ) {
    return using((arena) {
      final objectRef = object.reference;
      return returnType._instanceCallNullable(
        objectRef.pointer,
        pointer,
        toJValues(args, allocator: arena),
      );
    });
  }
}

/// A thin wrapper over a [JMethodIDPtr] of a static method.
extension type JStaticMethodId._fromPointer(JMethodIDPtr pointer) {
  JStaticMethodId._(JClass jClass, String name, String signature)
    : pointer = using((arena) {
        final jClassRef = jClass.reference;
        final ptr = Jni.env.GetStaticMethodID(
          jClassRef.pointer,
          name.toNativeChars(arena),
          signature.toNativeChars(arena),
        );
        if (ptr == nullptr) {
          throw NoSuchMethodError(name);
        }
        return ptr;
      });

  /// Calls the static method on [jClass] with the given arguments.
  DartT call<JavaT, DartT>(
    JClass jClass,
    JCallable<JavaT, DartT> returnType,
    List<dynamic> args,
  ) {
    final jClassRef = jClass.reference;
    return using(
      (arena) => returnType._staticCall(
        jClassRef.pointer,
        pointer,
        toJValues(args, allocator: arena),
      ),
    );
  }

  /// Calls the static method on [jClass] with the given arguments.
  DartT? callNullable<JavaT, DartT>(
    JClass jClass,
    JCallable<JavaT, DartT> returnType,
    List<dynamic> args,
  ) {
    final jClassRef = jClass.reference;
    return using(
      (arena) => returnType._staticCallNullable(
        jClassRef.pointer,
        pointer,
        toJValues(args, allocator: arena),
      ),
    );
  }
}

/// A thin wrapper over a [JMethodIDPtr] of a constructor.
extension type JConstructorId._fromPointer(JMethodIDPtr pointer) {
  JConstructorId._(JClass jClass, String signature)
    : pointer = using((arena) {
        final jClassRef = jClass.reference;
        final ptr = Jni.env.GetMethodID(
          jClassRef.pointer,
          '<init>'.toNativeChars(arena),
          signature.toNativeChars(arena),
        );
        if (ptr == nullptr) {
          throw NoSuchMethodError('<init>');
        }
        return ptr;
      });

  /// Constructs an instance of [jClass] with the given arguments.
  DartT call<DartT extends JObject>(JClass jClass, List<dynamic> args) {
    return using((arena) {
      final jClassRef = jClass.reference;
      return JObject.fromReference(
            JGlobalReference(
              Jni.env.NewObjectA(
                jClassRef.pointer,
                this as JMethodIDPtr,
                toJValues(args, allocator: arena),
              ),
            ),
          )
          as DartT;
    });
  }
}
