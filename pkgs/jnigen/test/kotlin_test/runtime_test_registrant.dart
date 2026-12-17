// Copyright (c) 2023, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:async';
import 'dart:isolate';

import 'package:jni/_internal.dart';
import 'package:jni/jni.dart';
import 'package:test/test.dart';

import '../test_util/callback_types.dart';
import '../test_util/java_gc.dart';
import 'bindings/kotlin.dart';

void _portContinuationIsolateEntry(
    (
      SendPort runnerPort,
      SendPort callbackPort,
      bool handleResult,
      bool busyWaitBeforeExit,
    ) args) async {
  final (runnerPort, callbackPort, handleResult, busyWaitBeforeExit) = args;
  final receivePort = ReceivePort();
  // ignore: invalid_use_of_internal_member
  final continuation = ProtectedJniExtensions.newPortContinuation(receivePort);
  // ignore: invalid_use_of_internal_member
  final continuationRefPtr = Jni.env.NewGlobalRef(continuation.pointer);
  runnerPort.send(continuationRefPtr.address);

  if (handleResult) {
    final rawAddress = await receivePort.first as int;
    // ignore: invalid_use_of_internal_member
    final jobj = JObject.fromReference(
      // ignore: invalid_use_of_internal_member
      JGlobalReference(JObjectPtr.fromAddress(rawAddress)),
    );
    final jstr = jobj.as(JString.type, releaseOriginal: true);
    callbackPort.send(jstr.toDartString(releaseOriginal: true));
  } else {
    receivePort.listen((_) {
      callbackPort.send('continuation resumed');
    });
    if (busyWaitBeforeExit) {
      final stopwatch = Stopwatch()..start();
      while (stopwatch.elapsed.inSeconds < 10) {}
    }
  }
  Isolate.current.kill();
}

void registerTests(String groupName, TestRunnerCallback test) {
  group(groupName, () {
    test('suspend return type uses the method type parameter', () async {
      await using((arena) async {
        final label = 'outer'.toJString()..releasedBy(arena);
        final value = 42.toJInteger()..releasedBy(arena);
        final outer = Shadow<JDouble, JString>(label)..releasedBy(arena);
        final inner = Shadow$Inner<JString, JInteger>(outer, value)
          ..releasedBy(arena);
        final result = await inner.echo<JInteger>(value);
        expect(result.toDartInt(releaseOriginal: true), 42);
        expect(inner.inner.toDartInt(releaseOriginal: true), 42);
        expect(outer.outer.toDartString(releaseOriginal: true), 'outer');
      });
    });

    test('Suspend functions', () async {
      await using((arena) async {
        final suspendFun = SuspendFun()..releasedBy(arena);
        final hello = await suspendFun.sayHello();
        expect(hello.toDartString(releaseOriginal: true), 'Hello!');
        const name = 'Bob';
        final helloBob =
            await suspendFun.sayHello$1(name.toJString()..releasedBy(arena));
        expect(helloBob.toDartString(releaseOriginal: true), 'Hello $name!');
        final noDelayHello = await suspendFun.sayHelloWithoutDelay();
        expect(noDelayHello.toDartString(releaseOriginal: true), 'Hello!');
        await expectLater(suspendFun.fail, throwsA(isA<JThrowable>()));
        await expectLater(
            suspendFun.failWithoutDelay, throwsA(isA<JThrowable>()));
        final noDelayNullableHello =
            await suspendFun.nullableHelloWithoutDelay(false);
        expect(noDelayNullableHello!.toDartString(releaseOriginal: true),
            'Hello!');
        final nullableHello = await suspendFun.nullableHello(false);
        expect(nullableHello!.toDartString(releaseOriginal: true), 'Hello!');
        final noDelayNull = await suspendFun.nullableHelloWithoutDelay(true);
        expect(noDelayNull, null);
        final asyncNull = await suspendFun.nullableHello(true);
        expect(asyncNull, null);

        expect(await suspendFun.nullableList(null), isNull);
        final list = await suspendFun.nullableList([
          'abc'.toJString(),
          null,
          'def'.toJString(),
        ].toJList());
        expect(
            list!.asDart().map((s) => s?.toDartString(releaseOriginal: true)),
            ['abc', null, 'def']);

        expect(suspendFun.result, 0);
        final voidFuture = suspendFun.noReturn();
        expect(voidFuture, isA<Future<void>>());
        expect(voidFuture, isNot(isA<Future<JObject>>()));
        await voidFuture;
        expect(suspendFun.result, 123);
      });
    });

    test('Top levels', () {
      expect(topLevel(), 42);
      expect(topLevel$1(), 42);
      expect(topLevelSum(10, 20), 30);
      expect(topLevelField, 42);
      expect(topLevelField$1, 42);
      topLevelField = 30;
      topLevelField$1 = 30;
      expect(topLevelField, 30);
      expect(topLevelField$1, 30);
    });

    test('Generics', () {
      using((arena) {
        final speed = Speed(10, SpeedUnit.MetrePerSec)..releasedBy(arena);
        expect(speed.convertValue(SpeedUnit.KmPerHour), closeTo(36, 1e-6));
      });
    });

    group('Operators', () {
      Operators testObject(int value, Arena arena) {
        return Operators(value)..releasedBy(arena);
      }

      test('+', () {
        using((arena) {
          final o24 = testObject(24, arena);
          final o18 = testObject(18, arena);
          expect((o24.plus(o18)..releasedBy(arena)).value, 42);
          expect(((o24 + o18)..releasedBy(arena)).value, 42);
        });
      });

      test('-', () {
        using((arena) {
          final o24 = testObject(24, arena);
          final o18 = testObject(18, arena);
          expect((o24.minus(o18)..releasedBy(arena)).value, 6);
          expect(((o24 - o18)..releasedBy(arena)).value, 6);
        });
      });

      test('*', () {
        using((arena) {
          final o2 = testObject(2, arena);
          final o3 = testObject(3, arena);
          expect((o2.times(o3)..releasedBy(arena)).value, 6);
          expect(((o2 * o3)..releasedBy(arena)).value, 6);
        });
      });

      test('/', () {
        using((arena) {
          final o24 = testObject(24, arena);
          final o3 = testObject(3, arena);
          expect((o24.div(o3)..releasedBy(arena)).value, 8);
          expect(((o24 / o3)..releasedBy(arena)).value, 8);
        });
      });

      test('%', () {
        using((arena) {
          final o24 = testObject(24, arena);
          final o5 = testObject(5, arena);
          expect((o24.rem(o5)..releasedBy(arena)).value, 4);
          expect(((o24 % o5)..releasedBy(arena)).value, 4);
        });
      });

      test('[], []=', () {
        using((arena) {
          // 25 in binary: 11001
          final o = testObject(25, arena);
          expect(o[0], true); // 1100[1]
          expect(o[1], false); // 110[0]1
          expect(o.get(2), false); // 11[0]01

          o[0] = false; // 1100[0]
          expect(o[0], false); // 1100[0]
          o.set(1, true); // 110[1]0
          expect(o[1], true); // 110[1]0
        });
      });

      test('<, <=, >, >=', () {
        using((arena) {
          final o24 = testObject(24, arena);
          final o18 = testObject(18, arena);
          expect(o24.compareTo(o18), greaterThan(0));
          expect(o18.compareTo(o24), lessThan(0));

          expect(o24 < o18, isFalse);
          expect(o24 <= o18, isFalse);
          expect(o24 > o18, isTrue);
          expect(o24 >= o18, isTrue);

          expect(o24 >= o24, isTrue);
          expect(o18 <= o18, isTrue);
        });
      });
    });

    test('Regression test #3235', () {
      // Regression test for https://github.com/dart-lang/native/issues/3235.
      // The important part of this test is that the bindings compile. Here we
      // just poke one of the APIs to make sure it loaded successfully.
      using((arena) {
        final obj = NIAllNullableTypes.new$2()..releasedBy(arena);
        expect(obj.intList, isNull);
        expect(obj.toString(), contains('NIAllNullableTypes'));
      });
    });

    group('Nullability', () {
      Nullability<JString?, JString> testObject(Arena arena) {
        return Nullability(
          null,
          'hello'.toJString(),
          null,
        )..releasedBy(arena);
      }

      test('Getters', () {
        using((arena) {
          final obj = testObject(arena);
          expect(
            obj.u.toDartString(releaseOriginal: true),
            'hello',
          );
          expect(obj.t, null);
          expect(obj.nullableU, null);
        });
      });
      test('Setters', () {
        using((arena) {
          final obj = testObject(arena);
          obj.nullableU = 'hello'.toJString()..releasedBy(arena);
          expect(
            obj.nullableU!
                .as(JString.type, releaseOriginal: true)
                .toDartString(releaseOriginal: true),
            'hello',
          );
          obj.nullableU = null;
          expect(
            obj.nullableU,
            null,
          );
        });
      });
      test('Methods', () {
        using((arena) {
          final obj = testObject(arena);
          expect(
            obj
                .list()
                .asDart()
                .first!
                .as(JString.type, releaseOriginal: true)
                .toDartString(releaseOriginal: true),
            'hello',
          );
          expect(obj.hello().toDartString(releaseOriginal: true), 'hello');
          expect(
            obj.nullableHello(false)!.toDartString(releaseOriginal: true),
            'hello',
          );
          expect(obj.nullableHello(true), null);
          expect(
            obj
                .classGenericEcho('hello'.toJString()..releasedBy(arena))
                .toDartString(releaseOriginal: true),
            'hello',
          );
          expect(
            obj
                .classGenericNullableEcho(
                    'hello'.toJString()..releasedBy(arena))!
                .toDartString(releaseOriginal: true),
            'hello',
          );
          expect(obj.classGenericNullableEcho(null), null);
          expect(
            obj
                .methodGenericEcho(
                  'hello'.toJString()..releasedBy(arena),
                )
                .toDartString(releaseOriginal: true),
            'hello',
          );
          expect(
            obj
                .methodGenericNullableEcho(
                  'hello'.toJString()..releasedBy(arena),
                )
                ?.toDartString(releaseOriginal: true),
            'hello',
          );
          expect(
            obj.methodGenericNullableEcho(null),
            null,
          );
          expect(
            obj
                .stringListOf('hello'.toJString()..releasedBy(arena))
                .asDart()[0]
                .toDartString(releaseOriginal: true),
            'hello',
          );
          expect(
            obj
                .nullableListOf('hello'.toJString()..releasedBy(arena))
                .asDart()[0]!
                .toDartString(releaseOriginal: true),
            'hello',
          );
          expect(obj.nullableListOf(null).asDart()[0], null);
          expect(
            obj
                .classGenericListOf('hello'.toJString()..releasedBy(arena))
                .asDart()[0]
                .toDartString(releaseOriginal: true),
            'hello',
          );
          expect(
            obj
                .classGenericNullableListOf(
                    'hello'.toJString()..releasedBy(arena))
                .asDart()[0]!
                .toDartString(releaseOriginal: true),
            'hello',
          );
          expect(obj.classGenericNullableListOf(null).asDart()[0], null);
          expect(
            obj
                .methodGenericListOf('hello'.toJString()..releasedBy(arena))
                .asDart()[0]
                .toDartString(releaseOriginal: true),
            'hello',
          );
          expect(
            obj
                .methodGenericNullableListOf<JString?>(
                  'hello'.toJString()..releasedBy(arena),
                )
                .asDart()[0]!
                .toDartString(releaseOriginal: true),
            'hello',
          );
          expect(
            obj.methodGenericNullableListOf(null).asDart()[0],
            null,
          );
          expect(
            obj
                .firstOf(['hello'.toJString()..releasedBy(arena)].toJList())
                .toDartString(releaseOriginal: true),
            'hello',
          );
          expect(
            obj
                .firstOfNullable(
                    ['hello'.toJString()..releasedBy(arena), null].toJList())!
                .toDartString(releaseOriginal: true),
            'hello',
          );
          expect(
            obj.firstOfNullable(
                [null, 'hello'.toJString()..releasedBy(arena)].toJList()),
            null,
          );
          expect(
            obj
                .classGenericFirstOf(
                    ['hello'.toJString()..releasedBy(arena)].toJList())
                .toDartString(releaseOriginal: true),
            'hello',
          );
          expect(
            obj
                .classGenericFirstOfNullable([
                  'hello'.toJString()..releasedBy(arena),
                  null,
                ].toJList())!
                .toDartString(releaseOriginal: true),
            'hello',
          );
          expect(
            obj.classGenericFirstOfNullable([
              null,
              'hello'.toJString()..releasedBy(arena),
            ].toJList()),
            null,
          );
          expect(
            obj
                .methodGenericFirstOf(
                    ['hello'.toJString()..releasedBy(arena)].toJList())
                .toDartString(releaseOriginal: true),
            'hello',
          );
          expect(
            obj
                .methodGenericFirstOfNullable([
                  'hello'.toJString()..releasedBy(arena),
                  null,
                ].toJList())!
                .toDartString(releaseOriginal: true),
            'hello',
          );
          expect(
            obj.methodGenericFirstOfNullable([
              null,
              'hello'.toJString()..releasedBy(arena),
            ].toJList()),
            null,
          );
        });
      });
      test('Inner class', () {
        using((arena) {
          final obj = testObject(arena);
          final innerObj =
              Nullability$InnerClass<JString?, JString, JInteger>(obj);
          expect(
            innerObj.f,
            isA<void Function(JString?, JString, JInteger)>(),
          );
        });
      });
    });

    group('Interface with suspend functions', () {
      test('return immediately', () async {
        var result = 0;
        final itf = SuspendInterface.implement($SuspendInterface(
          sayHello: () async => 'Hello'.toJString(),
          sayHello$1: (JString name) async =>
              'Hello ${name.toDartString()}'.toJString(),
          nullableHello: (bool returnNull) async =>
              returnNull ? null : 'Hello'.toJString(),
          sayInt: () async => JInteger(123),
          sayInt$1: (JInteger value) async => JInteger(10 * value.intValue()),
          nullableInt: (bool returnNull) async =>
              returnNull ? null : JInteger(123),
          nullableList: (JList<JString?>? list) async => list,
          noReturn: () async => result = 123,
        ));

        expect((await itf.sayHello()).toDartString(), 'Hello');
        expect((await itf.sayHello$1('Bob'.toJString())).toDartString(),
            'Hello Bob');
        expect((await itf.nullableHello(false))?.toDartString(), 'Hello');
        expect(await itf.nullableHello(true), null);
        expect((await itf.sayInt()).intValue(), 123);
        expect((await itf.sayInt$1(JInteger(456))).intValue(), 4560);
        expect((await itf.nullableInt(false))?.intValue(), 123);
        expect(await itf.nullableInt(true), null);
        expect(await itf.nullableList(null), null);
        expect(
            (await itf.nullableList(['abc'.toJString()].toJList()))
                ?.asDart()
                .map((s) => s?.toDartString(releaseOriginal: true)),
            ['abc']);
        await itf.noReturn();
        expect(result, 123);

        expect(
            (await consumeOnSameThread(itf)).toDartString(),
            '''
Hello
Hello Alice
Hello
123
7890
123
[abc, def]
kotlin.Unit
'''
                .trim());
        expect(
            (await consumeOnAnotherThread(itf)).toDartString(),
            '''
Hello
Hello Alice
Hello
123
7890
123
[abc, def]
kotlin.Unit
'''
                .trim());
      });

      test('return delayed', () async {
        var result = 0;
        final itf = SuspendInterface.implement($SuspendInterface(
          sayHello: () async {
            await Future<void>.delayed(const Duration(milliseconds: 100));
            return 'Hello'.toJString();
          },
          sayHello$1: (JString name) async {
            await Future<void>.delayed(const Duration(milliseconds: 100));
            return 'Hello ${name.toDartString()}'.toJString();
          },
          nullableHello: (bool returnNull) async {
            await Future<void>.delayed(const Duration(milliseconds: 100));
            return returnNull ? null : 'Hello'.toJString();
          },
          sayInt: () async {
            await Future<void>.delayed(const Duration(milliseconds: 100));
            return JInteger(123);
          },
          sayInt$1: (JInteger value) async {
            await Future<void>.delayed(const Duration(milliseconds: 100));
            return JInteger(10 * value.intValue());
          },
          nullableInt: (bool returnNull) async {
            await Future<void>.delayed(const Duration(milliseconds: 100));
            return returnNull ? null : JInteger(123);
          },
          nullableList: (JList<JString?>? list) async => list,
          noReturn: () async {
            await Future<void>.delayed(const Duration(milliseconds: 100));
            result = 123;
          },
        ));

        expect((await itf.sayHello()).toDartString(), 'Hello');
        expect((await itf.sayHello$1('Bob'.toJString())).toDartString(),
            'Hello Bob');
        expect((await itf.nullableHello(false))?.toDartString(), 'Hello');
        expect(await itf.nullableHello(true), null);
        expect((await itf.sayInt()).intValue(), 123);
        expect((await itf.sayInt$1(JInteger(456))).intValue(), 4560);
        expect((await itf.nullableInt(false))?.intValue(), 123);
        expect(await itf.nullableInt(true), null);
        expect(await itf.nullableList(null), null);
        expect(
            (await itf.nullableList(['abc'.toJString()].toJList()))
                ?.asDart()
                .map((s) => s?.toDartString(releaseOriginal: true)),
            ['abc']);
        await itf.noReturn();
        expect(result, 123);

        expect(
            (await consumeOnSameThread(itf)).toDartString(),
            '''
Hello
Hello Alice
Hello
123
7890
123
[abc, def]
kotlin.Unit
'''
                .trim());
        expect(
            (await consumeOnAnotherThread(itf)).toDartString(),
            '''
Hello
Hello Alice
Hello
123
7890
123
[abc, def]
kotlin.Unit
'''
                .trim());
      });

      test('throw immediately', () async {
        final itf = SuspendInterface.implement($SuspendInterface(
          sayHello: () async => throw Exception(),
          sayHello$1: (JString name) async => throw Exception(),
          nullableHello: (bool returnNull) async => throw Exception(),
          sayInt: () async => throw Exception(),
          sayInt$1: (JInteger value) async => throw Exception(),
          nullableInt: (bool returnNull) async => throw Exception(),
          nullableList: (JList<JString?>? list) async => throw Exception(),
          noReturn: () async => throw Exception(),
        ));

        await expectLater(itf.sayHello(), throwsA(isA<JThrowable>()));
        await expectLater(
            itf.sayHello$1('Bob'.toJString()), throwsA(isA<JThrowable>()));
        await expectLater(itf.nullableHello(false), throwsA(isA<JThrowable>()));
        await expectLater(itf.sayInt(), throwsA(isA<JThrowable>()));
        await expectLater(
            itf.sayInt$1(JInteger(456)), throwsA(isA<JThrowable>()));
        await expectLater(itf.nullableInt(false), throwsA(isA<JThrowable>()));
        await expectLater(itf.noReturn(), throwsA(isA<JThrowable>()));

        await expectLater(consumeOnSameThread(itf), throwsA(isA<JThrowable>()));
        await expectLater(
            consumeOnAnotherThread(itf), throwsA(isA<JThrowable>()));
      });

      test('throw delayed', () async {
        final itf = SuspendInterface.implement($SuspendInterface(
          sayHello: () async {
            await Future<void>.delayed(const Duration(milliseconds: 100));
            throw Exception();
          },
          sayHello$1: (JString name) async {
            await Future<void>.delayed(const Duration(milliseconds: 100));
            throw Exception();
          },
          nullableHello: (bool returnNull) async {
            await Future<void>.delayed(const Duration(milliseconds: 100));
            throw Exception();
          },
          sayInt: () async {
            await Future<void>.delayed(const Duration(milliseconds: 100));
            throw Exception();
          },
          sayInt$1: (JInteger value) async {
            await Future<void>.delayed(const Duration(milliseconds: 100));
            throw Exception();
          },
          nullableInt: (bool returnNull) async {
            await Future<void>.delayed(const Duration(milliseconds: 100));
            throw Exception();
          },
          nullableList: (JList<JString?>? list) async {
            await Future<void>.delayed(const Duration(milliseconds: 100));
            throw Exception();
          },
          noReturn: () async {
            await Future<void>.delayed(const Duration(milliseconds: 100));
            throw Exception();
          },
        ));

        await expectLater(itf.sayHello(), throwsA(isA<JThrowable>()));
        await expectLater(
            itf.sayHello$1('Bob'.toJString()), throwsA(isA<JThrowable>()));
        await expectLater(itf.nullableHello(false), throwsA(isA<JThrowable>()));
        await expectLater(itf.sayInt(), throwsA(isA<JThrowable>()));
        await expectLater(
            itf.sayInt$1(JInteger(456)), throwsA(isA<JThrowable>()));
        await expectLater(itf.nullableInt(false), throwsA(isA<JThrowable>()));
        await expectLater(itf.noReturn(), throwsA(isA<JThrowable>()));

        await expectLater(consumeOnSameThread(itf), throwsA(isA<JThrowable>()));
        await expectLater(
            consumeOnAnotherThread(itf), throwsA(isA<JThrowable>()));
      });
    });

    group('PortContinuation', () {
      test('successful flow', () async {
        final continuationPort = ReceivePort();
        final callbackPort = ReceivePort();
        final exitPort = ReceivePort();
        final isolate = await Isolate.spawn(
          _portContinuationIsolateEntry,
          (continuationPort.sendPort, callbackPort.sendPort, true, false),
          onExit: exitPort.sendPort,
        );
        final continuationAddress = await continuationPort.first as int;
        // ignore: invalid_use_of_internal_member
        final continuation = JObject.fromReference(
          JGlobalReference(Pointer<Void>.fromAddress(continuationAddress)),
        );

        final arg = 'testObject'.toJString();
        final weakRef = JWeakReference(arg);

        final continuationClass =
            JClass.forName('com/github/dart_lang/jni/PortContinuation');
        final resumeWithMethod = continuationClass.instanceMethodId(
          'resumeWith',
          '(Ljava/lang/Object;)V',
        );

        resumeWithMethod.call(continuation, jvoid.type, [arg]);
        arg.release();
        continuation.release();

        final resultStr = await callbackPort.first as String;
        expect(resultStr, 'testObject');

        isolate.kill(priority: Isolate.immediate);
        await exitPort.first;

        runJavaGC();
        expect(weakRef.isCollected, isTrue);
        weakRef.release();
      });

      test('destroyed before result is resumed', () async {
        final continuationPort = ReceivePort();
        final callbackPort = ReceivePort();
        final exitPort = ReceivePort();
        await Isolate.spawn(
          _portContinuationIsolateEntry,
          (continuationPort.sendPort, callbackPort.sendPort, false, false),
          onExit: exitPort.sendPort,
        );
        final continuationAddress = await continuationPort.first as int;
        // ignore: invalid_use_of_internal_member
        final continuation = JObject.fromReference(
          JGlobalReference(Pointer<Void>.fromAddress(continuationAddress)),
        );

        // Wait for the target isolate to exit before calling resumeWith.
        await exitPort.first;

        final arg = 'testObject'.toJString();
        final weakRef = JWeakReference(arg);

        final continuationClass =
            JClass.forName('com/github/dart_lang/jni/PortContinuation');
        final resumeWithMethod = continuationClass.instanceMethodId(
          'resumeWith',
          '(Ljava/lang/Object;)V',
        );

        resumeWithMethod.call(continuation, jvoid.type, [arg]);
        arg.release();
        continuation.release();

        expect(
          callbackPort.first.timeout(const Duration(milliseconds: 200)),
          throwsA(isA<TimeoutException>()),
        );

        // Arg is cleaned up even though message isn't delivered.
        runJavaGC();
        expect(weakRef.isCollected, isTrue);
        weakRef.release();
      });

      test('destroyed after resuming but before handling', () async {
        final continuationPort = ReceivePort();
        final callbackPort = ReceivePort();
        final exitPort = ReceivePort();
        final isolate = await Isolate.spawn(
          _portContinuationIsolateEntry,
          (continuationPort.sendPort, callbackPort.sendPort, false, true),
          onExit: exitPort.sendPort,
        );
        final continuationAddress = await continuationPort.first as int;
        // ignore: invalid_use_of_internal_member
        final continuation = JObject.fromReference(
          JGlobalReference(Pointer<Void>.fromAddress(continuationAddress)),
        );

        final arg = 'testObject'.toJString();
        final weakRef = JWeakReference(arg);

        final continuationClass =
            JClass.forName('com/github/dart_lang/jni/PortContinuation');
        final resumeWithMethod = continuationClass.instanceMethodId(
          'resumeWith',
          '(Ljava/lang/Object;)V',
        );

        resumeWithMethod.call(continuation, jvoid.type, [arg]);
        await Future<void>.delayed(const Duration(milliseconds: 200));
        isolate.kill(priority: Isolate.immediate);
        await exitPort.first;
        arg.release();
        continuation.release();

        expect(
          callbackPort.first.timeout(const Duration(milliseconds: 200)),
          throwsA(isA<TimeoutException>()),
        );

        // Arg is cleaned up even though message isn't delivered.
        runJavaGC();
        expect(weakRef.isCollected, isTrue);
        weakRef.release();
      });
    }, skip: !canRunJavaGC);
  });
}
