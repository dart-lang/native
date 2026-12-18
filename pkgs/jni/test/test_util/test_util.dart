// Copyright (c) 2023, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:jni/jni.dart';
import 'package:jni/src/build_util/build_util.dart';
import 'package:test/test.dart';

typedef TestCaseCallback = void Function();
typedef TestRunnerCallback = void
    Function(String description, TestCaseCallback test, {Object? skip});

final currentDir = Directory.current.uri;
final dllSuffix =
    Platform.isWindows ? 'dll' : (Platform.isMacOS ? 'dylib' : 'so');
final dllPrefix = Platform.isWindows ? '' : 'lib';
final dllPath =
    currentDir.resolve('build/jni_libs/${dllPrefix}dartjni.$dllSuffix');
final srcPath = currentDir.resolve('src/');

/// Fail if dartjni dll is stale.
void checkDylibIsUpToDate() {
  final dllFile = File.fromUri(dllPath);
  if (needsBuild(File.fromUri(dllPath), Directory.fromUri(srcPath))) {
    final cause = dllFile.existsSync()
        ? 'not up-to-date with source modifications'
        : 'not built';
    var message = '\nFatal: dartjni.$dllSuffix is $cause. Please run '
        '`dart run jni:setup` and try again.';
    if (stderr.supportsAnsiEscapes) {
      message = ansiRed + message + ansiDefault;
    }
    stderr.writeln(message);
    exit(1);
  }
}

void spawnJvm() {
  Jni.spawnIfNotExists(
    dylibDir: 'build/jni_libs',
    jvmOptions: [
      '-Xmx128m',
      '-Xcheck:jni',
      // Disable HotSpot PerfData to avoid its process-wide fchdir() to
      // /tmp/hsperfdata_* during JNI_CreateJavaVM racing with concurrent
      // Dart test isolates resolving relative paths.
      '-XX:-UsePerfData',
    ],
  );
}

bool get assertsEnabled {
  var enabled = false;
  assert(() {
    enabled = true;
    return true;
  }());
  return enabled;
}

final _executeInternalCommand = DynamicLibrary.process().lookupFunction<
    Void Function(Pointer<Char>, Pointer<Void>),
    void Function(Pointer<Char>, Pointer<Void>)>('Dart_ExecuteInternalCommand');

/// Triggers a synchronous Dart GC.
///
/// Only supported when `!Platform.isAndroid`.
void doGC() {
  assert(!Platform.isAndroid);
  final gcNow = 'gc-now'.toNativeUtf8();
  _executeInternalCommand(gcNow.cast(), nullptr);
  calloc.free(gcNow);
}

/// Triggers Dart GC and yields so finalizers have a chance to run.
///
/// Only supported when `!Platform.isAndroid`.
Future<void> doGCAndWaitForFinalizers() async {
  doGC();
  await Future<void>.delayed(Duration.zero);
  doGC();
}

final _weakRefClass = JClass.forName('java/lang/ref/WeakReference');
final _weakRefCtor = _weakRefClass.constructorId('(Ljava/lang/Object;)V');
final _weakRefGet =
    _weakRefClass.instanceMethodId('get', '()Ljava/lang/Object;');
final _runtimeClass = JClass.forName('java/lang/Runtime');
final _runtimeGetter =
    _runtimeClass.staticMethodId('getRuntime', '()Ljava/lang/Runtime;');
final _runtime = _runtimeGetter(_runtimeClass, JObject.type, []);
final _runtimeGc = _runtimeClass.instanceMethodId('gc', '()V');

/// Creates a Java `WeakReference` to [target], registered for release with
/// [arena].
JObject makeWeakRef(JObject target, Arena arena) =>
    _weakRefCtor(_weakRefClass, [target])..releasedBy(arena);

bool _isAlive(JObject weakRef) {
  final referent = _weakRefGet.callNullable(weakRef, JObject.type, []);
  if (referent == null) return false;
  referent.release();
  return true;
}

List<JObject> _uncollected(List<JObject> weakRefs) {
  var remaining = weakRefs;
  // Runtime.getRuntime().gc() is only a hint to the JVM, and some collectors or
  // runtimes may require multiple cycles to clear WeakReferences.
  for (var i = 0; i < 5 && remaining.isNotEmpty; i++) {
    _runtimeGc(_runtime, jvoid.type, []);
    remaining = [
      for (final ref in remaining)
        if (_isAlive(ref)) ref,
    ];
  }
  return remaining;
}

/// Triggers Java GC (without triggering Dart GC) and returns whether the
/// referent of [weakRef] has been collected.
bool isJavaObjectCollected(JObject weakRef) => _uncollected([weakRef]).isEmpty;

/// Asserts that every referent in [weakRefs] is collected by the JVM.
void expectCollected(List<JObject> weakRefs) {
  expect(_uncollected(weakRefs), isEmpty);
}

/// Creates a [JList] of fresh [JString]s and tracks each element in [arena].
/// The caller owns the returned [JList].
(JList<JString>, List<JObject>) makeTrackedJList(
    List<String> values, Arena arena) {
  final list = <JString>[].toJList();
  return (list, _trackStrings(values, arena, list.add));
}

/// Creates a [JSet] of fresh [JString]s and tracks each element in [arena].
/// The caller owns the returned [JSet].
(JSet<JString>, List<JObject>) makeTrackedJSet(
    List<String> values, Arena arena) {
  final set = <JString>{}.toJSet();
  return (set, _trackStrings(values, arena, set.add));
}

/// Creates a [JMap] of fresh [JString] entries and tracks keys/values in
/// [arena]. The caller owns the returned [JMap].
(JMap<JString, JString>, List<JObject>) makeTrackedJMap(
    Map<String, String> entries, Arena arena) {
  final map = <JString, JString>{}.toJMap();
  final refs = <JObject>[];
  for (final e in entries.entries) {
    e.key.toJString().use((k) => e.value.toJString().use((v) {
          refs.addAll([makeWeakRef(k, arena), makeWeakRef(v, arena)]);
          map.put(k, v)?.release();
        }));
  }
  return (map, refs);
}

/// Creates a [JArray] of fresh [JString]s and tracks each element in [arena].
/// The caller owns the returned [JArray].
(JArray<JString>, List<JObject>) makeTrackedJArray(
    List<String> values, Arena arena) {
  return using((tmp) {
    final strings = [for (final v in values) v.toJString()..releasedBy(tmp)];
    final refs = [for (final s in strings) makeWeakRef(s, arena)];
    return (JArray.of(JString.type, strings), refs);
  });
}

List<JObject> _trackStrings(
  List<String> values,
  Arena arena,
  void Function(JString value) add,
) =>
    [
      for (final value in values)
        value.toJString().use((s) {
          add(s);
          return makeWeakRef(s, arena);
        }),
    ];
