## 9.7.0-wip

- Add a non-throwing `fromValueOrNull` method to the enums in the bindings (eg
  `NSComparisonResult`), which returns `null` for unknown values. `fromValue`
  still throws an `ArgumentError`.
- Fix a [bug](https://github.com/dart-lang/native/issues/3841) where failing to
  construct a listener or blocking block (eg failing to resolve a block
  trampoline) leaked the underlying `RawReceivePort` and `NativeCallable`,
  preventing the isolate from exiting.
- Improve error messages when loading an Objective-C class, protocol, or block
  trampoline fails: `FailedToLoadClassException` and
  `FailedToLoadProtocolException` now tell users to check that the defining
  library or framework is linked into their app, and `newBlockPort` /
  `newBlockingBlockPort` now throw `FailedToLoadBlockTrampolineException` with
  guidance to compile and include the generated `.m` file.

## 9.6.4

- Link the native support library against Foundation. Loading a built-in
  Foundation class (eg `NSArray`) no longer throws an internally caught
  `ArgumentError` before falling back to `objc_getClass`, which stopped
  debuggers that break on all exceptions.
- Fix a [bug](https://github.com/dart-lang/native/issues/3786) where object
  validity debug checks would fail on the iOS simulator for some objects.

## 9.6.3

- Make the `NSInputStream` returned by `toNSInputStream` avoid copying the
  data added to it, and avoid moving the unread data after every read. For
  large chunks of data, this makes reading up to 1.8x faster and halves memory
  use.
- Make `toNSData` copy the data once, rather than twice.
- Increase the amount of data that `toNSInputStream` buffers ahead of the
  reader from 4 KiB to 1 MiB, which makes reading the returned `NSInputStream`
  up to 7x faster.
- Fix a [bug](https://github.com/dart-lang/native/issues/3750) in the
  `NSInputStream` returned by `toNSInputStream` where a read that was waiting
  for data never returned if the stream was closed or if the isolate that
  created the stream exited. The read now returns `-1`, and sets `streamError`
  if the isolate exited.
- Fix a [bug](https://github.com/dart-lang/native/issues/3752) in the
  `NSInputStream` returned by `toNSInputStream` when it is scheduled in a run
  loop. The stream now sends `NSStreamEvent`s to its delegate, and
  `hasBytesAvailable` only returns `YES` if a read won't wait. Before, a reader
  that waited for events never received any, and a reader that read when
  `hasBytesAvailable` returned `YES` blocked its run loop until data arrived.
- Use minor and patch versions of iOS and macOS deployment targets from
  `package:code_assets` 2.2.0 in the native support library's build hook.
- Replace the expensive debug assert that blocks and objects are valid with a
  cheaper and safer check.

## 9.6.2

- Fix potential memory leaks when converting a Dart `String` to a `NSString`
  (via `toNSString` or the `NSString` constructor) because the created
  `NSString` was added to the autorelease pool.
- Fix potential memory leaks when calling the following Objective-C collection
  factories because the created collection was added to the autorelease pool:
    - `NSArray.filled`
    - `NSArray.of`
    - `NSMutableArray.filled`
    - `NSMutableArray.of`
    - `NSDictionary.of`
    - `NSDictionary.fromEntries`
    - `NSMutableDictionary.of`
    - `NSMutableDictionary.fromEntries`
    - `NSSet.of`
    - `NSMutableSet.of`
- Fix potential memory leaks when converting a Dart `int`, `double`, `num` or
  `bool` to a `NSNumber` (via `toNSNumber`) because the created `NSNumber` was
  added to the autorelease pool.
- Replace `NSDate.dateWithTimeIntervalSince1970` with
  `NSDate.alloc().initWithTimeIntervalSince1970`. `NSDate` uses pointer
  tagging rather than reference counting for the entire range of `DateTime`
  so this change is for consistency (and not rely on an implementation
  detail), not correctness.
- Fix a crash in the `NSInputStream` returned by `toNSInputStream`: reading
  from or closing the stream after its Dart side had already closed it raised
  `NSInternalInconsistencyException` ("DartInputStreamAdapter:
  Dart_PostCObject_DL failed") and aborted the process. `NSURLSession` does
  exactly that with a request body stream when the request completes with an
  error or is cancelled right after it starts. `close` is now idempotent, and
  a read on a closed stream (or one whose Dart owner is gone) fails with -1
  instead of asserting.
- Fix a bug where `toNSData`/`toNSMutableData` added the returned `NSData`
  to the autorelease pool.
- Fix a bug where `toNSInputStream` would create cycles between Dart and
  Objective-C.

## 9.6.0

- Add a bunch more categories to the bindings.
- Bump `package:code_assets` dependency to `^2.0.0`.

## 9.5.0

- Add internal utils required to support FFIgen's new port based blocks.
- Make an internal-only FFI struct, `DOBJC_Context`, opaque. This is
  technically a breaking change, but it's extremely unlikely that any users are
  using these internal structs (and doing so would be a mistake).

## 9.4.1

- Fix a [bug](https://github.com/flutter/flutter/issues/186794) related to
  a misconfigured build hook.

## 9.4.0

- Fix a [bug](https://github.com/dart-lang/native/issues/3209) where a Dart GC
  safepoint during a non-leaf FFI call could prematurely release an ObjC block
  before ObjC retained it, causing an EXC_BAD_ACCESS crash.
- Fix (https://github.com/dart-lang/native/issues/2877) such that all
  occurances of ObjCObject `isA` now accepts a nullable `ObjCObject?` and
  returns `false` when input is`null`
- Removed `NSOrderedCollectionChange.init()`. This is not a breaking change
  because this method never would have worked, as it doesn't exist in
  Objective-C.
- Fix a [bug](https://github.com/dart-lang/native/issues/3290) where missing
  debug symbols caused app store valiadtion warnings.
- Removed some test-only utilities from the release dylib (fixes [#2999](https://github.com/dart-lang/native/issues/2999)).
- Added `bool.toNSNumber()` extension method, `NSNumber.isBool` check and
  converter support for bool.
- Remove dependency on native_toolchain_c.
- Add an optional `loader` param to `getClass` and `getProtocol`, which will be
  called to load the class/protocol. If the `loader` fails, it falls back to the
  ObjC runtime functions, `objc_getClass` and `objc_getProtocol`.

## 9.3.0

- `autoReleasePool` now returns the value produced by its callback.

## 9.2.5

- Fix a [bug](https://github.com/dart-lang/native/issues/3011) by adding
  minimum OS version flags to the build script.

## 9.2.4

- Fix a [bug](https://github.com/dart-lang/native/issues/2990) build hook path
  issue that could pass percent-encoded cache paths to clang, leading to missing
  source file errors.

## 9.2.3

- Fix a [bug](https://github.com/dart-lang/native/issues/2973) where the
  objective_c framework was rejected by the Apple app store due to code signing
  issues.

## 9.2.2

- Fix a [bug](https://github.com/dart-lang/http/issues/1861) where the build
  failed on older versions of XCode.

## 9.2.1

- Fix [bug](https://github.com/dart-lang/native/issues/2824) where the build
  hook was trying to access the code config if it was not provided.
- Bump minimum Dart version to 3.10.0.

## 9.2.0

- Migrate to from a Flutter plugin to native assets. This enables
  package:objective_c to be used in command line apps.

## 9.1.0

- Use FFIgen 20.1.0

## 9.0.0

- Use FFIgen 20.0.0
- __Breaking change__: The collection classes, `NSArray`, `NSSet`,
  `NSDictionary`, and their mutable counterparts, no longer directly implement
  the corresponding Dart collections. Instead they each have a `.toDart()`
  method that wraps the class in an adapter that implements the Dart collection.
  Note that this is a *shallow* conversion. For deep conversions, continue using
  `toObjCObject` and `toDartObject`.
- __Breaking change__: Rename the internal C types `ObjCObject` and
  `ObjCProtocol` to `ObjCObjectImpl` and `ObjCProtocolImpl` respectively.
- __Breaking change__: Rename the internal Dart types `ObjCObjectBase` and
  `ObjCProtocolBase` to `ObjObject` and `ObjCProtocol` respectively.
- Fix missing `NSNumber` category includes in iOS and macOS `objective_c.m`
  files.
- Add `NSBundle` and `NSNull` to the bindings.
- Add `autoReleasePool` function.
- Fix a [bug](https://github.com/dart-lang/native/issues/2627) where
  `NSMutableDictionary.of` returned a `NSDictionary`.
- Add `NSErrorException` class.

## 8.1.0

- Bump minimum Dart version to 3.8.0.
- Support the KVO pattern by adding `Observer`, `Observation`, and
  `NSObject.addObserver`.
- Remove a reference cycle between Dart and the `NSInputStream` returned by
  `toNSInputStream`.

## 8.0.0

- Use FFIgen 19.0.0
- `NSArray` is now a Dart `Iterable` and `NSMutableArray` is now a Dart `List`.
- `NSDictionary` and `NSMutableDictionary` are now Dart `Map`s.
- `NSSet` and `NSMutableSet` are now Dart `Set`s.
- Add `.toNSNumber()` extension method to `int`, `double`, and `num`.
- Add `DateTime.toNSDate()` and `NSDate.toDateTime()` extension methods.
- Add `CFStringRef.toDartString()` and `CFStringRef.toNSString()`.
- Add `toObjCObject` and `toDartObject` that automatically convert between
  supported Objective C and Dart types.
- Added various interfaces, protocols, categories etc to the built ins, such as
  NSPort and NSTimer.

## 7.1.0

- Use FFIgen 18.1.0

## 7.0.0

- Use FFIgen 18.0.0
- `ObjCProtocolBuilder` supports implementing protocol methods directly using a
  block.
- Change how `ObjCProtocolBuilder` is implemented to fix
  [a bug](https://github.com/dart-lang/http/issues/1702), by removing all uses
  of `NSProxy`. This causes a couple of very minor breaking changes:
  - __Breaking change__: It's no longer possible to add more methods to an
    `ObjCProtocolBuilder` after `build()` has been invoked.
  - __Breaking change__: Remove `NSProxy` from the bindings. Rename
    `DOBJCDartProxyBuilder` to `DOBJCDartProtocolBuilder` and `DOBJCDartProxy`
    to `DOBJCDartProtocol` and change their APIs. Users should not be using
    these classes.
- __Breaking change__: Some API names have changed due to FFIgen's new duplicate
  identifier renaming logic. `$` is now used as a delimiter, to match JNIgen's
  renaming logic.
- Added a `checkOsVersion` function.

## 6.0.0

- Use FFIgen 17.0.0

## 5.0.0

- __Breaking change__: Rename the `NSString` to `String` conversion method from
  `toString()` to `toDartString()`.
- Add `ObjCProtocolBase`, which all code genned protocols implement.
- Add various ObjC categories (extension methods) to the built in classes.
- Add various ObjC protocols to the bindings.
- Make all visible API types public.
- Add a `osVersion` getter, which returns the current MacOS/iOS version.
- Fixed [a bug](https://github.com/dart-lang/native/issues/1978) where Dart API
  symbols could be null despite Dart_InitializeApiDL returning successfully.

## 4.1.0

- Use FFIgen 16.1.0
- Reduces the chances of duplicate symbols by adding a `DOBJC_` prefix.
- Ensure that required symbols are available to FFI even when the final binary
  is linked with `-dead_strip`.
- Add support for blocking ObjC protocol methods.

## 4.0.0

- Use FFIgen 16.0.0
- Add `NSOrderedCollectionDifference` to the package.
- __Breaking change__: As part of FFIgen 16.0.0, the way ObjC categories are
  generated has changed. Instead of inserting their methods into the interface,
  categories now generate Dart extension methods. For ordinary methods this
  makes no difference, but static methods now need to be invoked on the
  extension instead of on the class. `MyInterface.staticMethod` must change to
  `MyCategory.staticMethod`
- __Breaking change__`: Another effect of the category overhaul is that we don't
  automatically included all categories any more. This reduces the ammount of
  bindings generated by omitting methods from obscure categories that most users
  don't need. If you notice that a method you were using is now missing, there
  are two options:
    1. Look up which category it came from in the Apple documentation, and
       generate bindings for that category yourself in your own package.
    2. If the category is common/important enough that it should be included
       in package:objective_c, file a bug and we'll consider adding it back in.
- Fixed [a bug](https://github.com/dart-lang/native/issues/1702) where missing
  methods could cause runtime errors, even if they weren't being implemented.
- Throw more useful errors in all internal failure cases.
- Added `ObjCProtocolMethod.isAvailable` getter, to make it easier to implement
  fallback logic if a method is missing at runtime.

## 3.0.0

- Add the following stream-related types to the core package:
  - `NSInputStream`
  - `NSOutputStream`
  - `NSRunLoop`
  - `NSStream`
  - `NSStreamDelegate`
  - `NSStreamEvent`
  - `NSStreamStatus`
- Add `UnimplementedOptionalMethodException`, which is thrown by the ObjC
  bindings if an optional method is invoked, and the instance doesn't implement
  the method.
- Dispatch all object/block releases to the main thread.
- Add utils for converting Dart `String`s to Objective-C selectors and back.
- Require Dart 3.4 or later (due to the use of `dart:ffi`
  `Struct.create` by `package:ffigen`).
- __Breaking change__: Return structs from ObjC methods by value instead of
  taking a struct return pointer.

## 2.0.0

- Drop API methods that are deprecated in the oldest versions of iOS and macOS
  that flutter supports.
- Added `ObjCBlock`, which is the new user-facing representation of ObjC blocks.
- Migrate to ARC (Automatic Reference Counting).
- Enable ObjC objects and blocks to be sent between isolates.
- Add `autorelease` and `retainAndAutorelease` methods to ObjC objects and
  blocks.
- __Breaking change__: Remove some convenience methods from `_ObjCRefHolder`:
  `isReleased`, `release`, `pointer`, and `retainAndReturnPointer`. Uses of
  these methods now need to go through `.ref`. Eg `obj.pointer` becomes
  `obj.ref.pointer`.

## 1.1.0

- Add `DartProxy`, which is an implementation of `NSProxy` that enables
  implementing ObjC protocols from Dart. Also adds `DartProxyBuilder` for
  constructing `DartProxy`.
- Add some extensions methods for `NSMutableData`.
- Fix the `NSError` bindings so that they're not empty.
- Add `ObjCProtocolBuilder`, which is an ergonomic wrapper around
  `DartProxyBuilder`.
- Add `ObjCProtocolMethod`, which contains all the information that
  `ObjCProtocolBuilder` needs to implement a method. These objects are created
  by the FFIgen bindings for a protocol.
- Make all of the code-genned structs and enums public so they can be reused by
  user bindings.
- Use `package:dart_flutter_team_lints`.

## 1.0.1

- Mention experimental status in readme.

## 1.0.0

- Move sharable code from FFIgen's generated code into this package, including
  `ObjCObjectBase`, and `ObjCBlockBase`, as well as the core Objective C runtime
  functions (except `objc_msgSend`, which is library specific).
- Move core ObjC classes such as `NSString` into this package.
- Delete Dart functions associated with ObjC closure blocks when the block is
  destroyed. Fixes https://github.com/dart-lang/native/issues/204
- Improve debuggability of memory management errors.
