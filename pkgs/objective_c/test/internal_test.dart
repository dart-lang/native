// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

// Objective C support is only available on mac.
@TestOn('mac-os')
library;

import 'dart:async';
import 'dart:ffi';
import 'dart:isolate';

import 'package:ffi/ffi.dart';
import 'package:objective_c/objective_c.dart';
import 'package:objective_c/src/internal.dart'
    show
        BlockCallbackPointer,
        BlockPtr,
        ContextPtr,
        ObjectPtr,
        getClass,
        getProtocol,
        isValidBlock,
        isValidObject,
        newBlockPort,
        newBlockingBlockPort;
import 'package:objective_c/src/objective_c_bindings.g.dart'
    show ObjCBlock_ffiVoid_ffiVoid_NSStream_NSStreamEvent;
import 'package:objective_c/src/runtime_bindings.g.dart'
    show NSConcreteGlobalBlock, NSConcreteStackBlock, getObjectClass;
import 'package:test/test.dart';

import 'util.dart';

@Native<Pointer<Void>>(
  symbol: r'OBJC_CLASS_$_NSArray',
  assetId: 'package:objective_c/objective_c.dylib',
)
external Pointer<Void> _nsArrayClassSymbol;

@Native<BlockPtr Function(Int64, ContextPtr)>(
  symbol: '_missing_block_trampoline_3841',
  assetId: 'package:objective_c/objective_c.dylib',
)
external BlockPtr _missingBlockTrampoline(int port, ContextPtr context);

@Native<BlockPtr Function(Int64, ContextPtr, BlockCallbackPointer)>(
  symbol: '_missing_blocking_block_trampoline_3841',
  assetId: 'package:objective_c/objective_c.dylib',
)
external BlockPtr _missingBlockingBlockTrampoline(
  int port,
  ContextPtr context,
  BlockCallbackPointer direct,
);

void _runInIsolateAndReportTrampolineException(
  (SendPort, void Function()) args,
) {
  final (resultPort, action) = args;
  try {
    action();
    resultPort.send(false);
  } on Object catch (e) {
    resultPort.send(e is FailedToLoadBlockTrampolineException);
  }
}

Future<void> _expectIsolateExitsAfterThrowing(void Function() action) async {
  final resultPort = ReceivePort();
  final exitPort = ReceivePort();
  Isolate? isolate;
  addTearDown(() {
    isolate?.kill(priority: Isolate.immediate);
    resultPort.close();
    exitPort.close();
  });

  isolate = await Isolate.spawn(_runInIsolateAndReportTrampolineException, (
    resultPort.sendPort,
    action,
  ), onExit: exitPort.sendPort);

  expect(await resultPort.first, isTrue);
  await expectLater(
    exitPort.first.timeout(const Duration(seconds: 5)),
    completes,
  );
}

void _callNewBlockPortWithMissingTrampoline() {
  newBlockPort(_missingBlockTrampoline, (_) {}, true);
}

void _callNewBlockingBlockPortWithMissingTrampoline() {
  newBlockingBlockPort(_missingBlockingBlockTrampoline, (_) {}, true);
}

WeakReference<Object> _createLeakedCallbackWeakRef(
  void Function(void Function(ObjectPtr)) callNewPort,
) {
  final sentinel = Object();
  final weakRef = WeakReference(sentinel);
  expect(
    () => callNewPort((_) => sentinel),
    throwsA(isA<FailedToLoadBlockTrampolineException>()),
  );
  return weakRef;
}

void main() {
  group('getClass', () {
    test('built-in class symbol resolves through the support library', () {
      // The generated bindings load classes through their OBJC_CLASS_$
      // symbols, and only fall back to objc_getClass if the lookup throws.
      final clazz = Native.addressOf<Pointer<Void>>(_nsArrayClassSymbol);
      expect(clazz.address, getClass('NSArray').address);
    });

    test('missing class throws actionable error message', () {
      expect(
        () => getClass('NonExistentClassForTesting'),
        throwsA(
          isA<FailedToLoadClassException>().having(
            (e) => e.toString(),
            'toString',
            allOf(
              contains('NonExistentClassForTesting'),
              contains('linked into your app'),
            ),
          ),
        ),
      );
    });
  });

  group('getProtocol', () {
    test('missing protocol throws actionable error message', () {
      expect(
        () => getProtocol('NonExistentProtocolForTesting'),
        throwsA(
          isA<FailedToLoadProtocolException>().having(
            (e) => e.toString(),
            'toString',
            allOf(
              contains('NonExistentProtocolForTesting'),
              contains('linked into your app'),
            ),
          ),
        ),
      );
    });
  });

  group('isValidObject', () {
    test('valid objects', () {
      final obj = NSObject();
      expect(isValidObject(obj.ref.pointer), isTrue);
      expect(isValidBlock(obj.ref.pointer.cast()), isFalse);

      final str = 'Hello'.toNSString();
      expect(isValidObject(str.ref.pointer), isTrue);
      expect(isValidBlock(str.ref.pointer.cast()), isFalse);

      final num = 123.toNSNumber();
      expect(isValidObject(num.ref.pointer), isTrue);
      expect(isValidBlock(num.ref.pointer.cast()), isFalse);
    });

    test('null pointer', () {
      expect(isValidObject(nullptr), isFalse);
      expect(isValidBlock(nullptr), isFalse);
    });

    test('zeroed memory', () {
      final ptr = calloc<Uint64>();
      expect(isValidObject(ptr.cast()), isFalse);
      expect(isValidBlock(ptr.cast()), isFalse);
      calloc.free(ptr);
    });

    test('block pointer', () {
      final block =
          ObjCBlock_ffiVoid_ffiVoid_NSStream_NSStreamEvent.fromFunction(
            (_, _, _) {},
          );
      expect(isValidBlock(block.ref.pointer), isTrue);
      expect(isValidObject(block.ref.pointer.cast()), isTrue);

      final obj = ObjCObject(
        block.ref.pointer.cast(),
        retain: true,
        release: true,
      );
      expect(obj.ref.pointer, block.ref.pointer.cast());

      final rawBlock = calloc<ObjCBlockImpl>();
      for (final isa in [
        Native.addressOf<Array<Pointer<Void>>>(NSConcreteGlobalBlock),
        Native.addressOf<Array<Pointer<Void>>>(NSConcreteStackBlock),
      ]) {
        rawBlock.ref.isa = isa.cast();
        expect(isValidBlock(rawBlock), isTrue);
        expect(isValidObject(rawBlock.cast()), isTrue);
      }
      calloc.free(rawBlock);
    });

    test('class pointer', () {
      final clazz = getClass('NSObject');
      expect(isValidObject(clazz), isTrue);
      expect(isValidObject(getObjectClass(clazz)), isTrue);

      final clazzObj = NSObject.class$();
      expect(isValidObject(clazzObj.ref.pointer), isTrue);
    });

    test('c string in heap memory', () {
      final strPtr = 'not an objc object'.toNativeUtf8();
      final res = isValidObject(strPtr.cast());
      calloc.free(strPtr);
      expect(res, isFalse);
    });

    test('garbage memory', () {
      final ptr = calloc<Uint64>();
      for (final val in [
        1,
        2,
        0x1234,
        0x12345678,
        0xdeadbeef,
        0xdeadbeefcafebabe,
        0xffffffffffffffff,
      ]) {
        ptr.value = val;
        expect(
          isValidObject(ptr.cast()),
          isFalse,
          reason: 'val: 0x${val.toRadixString(16)}',
        );
      }
      calloc.free(ptr);
    });

    test('unmapped pointer', () {
      for (final addr in [
        2,
        0x1234,
        0x12345678,
        0xdeadbeef,
        0xffffffffffffffff,
      ]) {
        expect(
          isValidObject(Pointer.fromAddress(addr)),
          isFalse,
          reason: 'addr: 0x${addr.toRadixString(16)}',
        );
        expect(
          isValidBlock(Pointer.fromAddress(addr)),
          isFalse,
          reason: 'addr: 0x${addr.toRadixString(16)}',
        );
      }
    });

    test('freed object', () {
      final obj = NSObject();
      final ptr = obj.ref.pointer;
      expect(isValidObject(ptr), isTrue);
      obj.ref.release();
      expect(isValidObject(ptr), isFalse);
    });

    test('protocol builder', () {
      final rawBuilder = ObjCProtocolBuilder();
      final rawObj = rawBuilder.build(keepIsolateAlive: false);
      expect(isValidObject(rawObj.ref.pointer), isTrue);
      expect(isValidBlock(rawObj.ref.pointer.cast()), isFalse);
      expect(isValidObject(getObjectClass(rawObj.ref.pointer)), isTrue);

      final obj = NSStreamDelegate$Builder.implementAsListener(
        stream_handleEvent_: (_, _) {},
        $keepIsolateAlive: false,
      );
      expect(isValidObject(obj.ref.pointer), isTrue);
      expect(isValidBlock(obj.ref.pointer.cast()), isFalse);
      expect(isValidObject(getObjectClass(obj.ref.pointer)), isTrue);
    });
  });

  group('newBlockPort', () {
    test('throws actionable error when trampoline fails to load', () {
      expect(
        _callNewBlockPortWithMissingTrampoline,
        throwsA(
          isA<FailedToLoadBlockTrampolineException>()
              .having((e) => e.cause, 'cause', isA<ArgumentError>())
              .having(
                (e) => e.toString(),
                'toString',
                allOf(
                  contains('.m file'),
                  contains('_missing_block_trampoline_3841'),
                ),
              ),
        ),
      );
    });

    test('closes port when maker throws so isolate can exit', () async {
      await _expectIsolateExitsAfterThrowing(
        _callNewBlockPortWithMissingTrampoline,
      );
    });

    test('releases callback when maker throws', () {
      final weakRef = _createLeakedCallbackWeakRef(
        (callback) => newBlockPort(_missingBlockTrampoline, callback, false),
      );
      doGC();
      expect(weakRef.target, isNull);
    }, skip: !canDoGC);
  });

  group('newBlockingBlockPort', () {
    test('throws actionable error when trampoline fails to load', () {
      expect(
        _callNewBlockingBlockPortWithMissingTrampoline,
        throwsA(
          isA<FailedToLoadBlockTrampolineException>()
              .having((e) => e.cause, 'cause', isA<ArgumentError>())
              .having(
                (e) => e.toString(),
                'toString',
                allOf(
                  contains('.m file'),
                  contains('_missing_blocking_block_trampoline_3841'),
                ),
              ),
        ),
      );
    });

    test('closes port when maker throws so isolate can exit', () async {
      await _expectIsolateExitsAfterThrowing(
        _callNewBlockingBlockPortWithMissingTrampoline,
      );
    });

    test('releases callback when maker throws', () {
      final weakRef = _createLeakedCallbackWeakRef(
        (callback) => newBlockingBlockPort(
          _missingBlockingBlockTrampoline,
          callback,
          false,
        ),
      );
      doGC();
      expect(weakRef.target, isNull);
    }, skip: !canDoGC);
  });
}
