// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

// ignore_for_file: lines_longer_than_80_chars

import 'dart:convert';
import 'dart:io';

import 'package:hooks/hooks.dart' show BuildError;
import 'package:jnigen/src/bindings/dart_generator.dart';
import 'package:jnigen/src/bindings/excluder.dart';
import 'package:jnigen/src/bindings/linker.dart';
import 'package:jnigen/src/bindings/renamer.dart';
import 'package:jnigen/src/config/config_types.dart';
import 'package:jnigen/src/elements/elements.dart' as jnigen;
import 'package:path/path.dart' as p;
import 'package:proguard_assets/proguard_assets.dart';
import 'package:record_use/record_use.dart';
import 'package:test/test.dart';

import '../hook/link.dart' as link_hook;

final class _HookExit implements Exception {
  _HookExit(this.exitCode);
  final int exitCode;
}

/// Compiles [dartSource] with `dart compile aot-snapshot --recorded-uses` and
/// returns the URI of the resulting `recorded_uses.json`, filtered to
/// definitions in `package:jni` (matching `package:hooks_runner`).
///
/// TODO(https://github.com/dart-lang/native/issues/681): Replace this manual
/// `dart compile aot-snapshot --recorded-uses` invocation once `package:hooks`
/// or `package:record_use` provides first-class helpers for testing the two
/// stages independently (Dart source -> recorded uses, and recorded uses ->
/// link hook).
Future<Uri> _compileWithRecordedUses(
  Directory tempDir,
  String dartSource, {
  String fileName = 'main.dart',
  bool filterToJni = true,
}) async {
  final entryFile = File(p.join(tempDir.path, fileName))
    ..writeAsStringSync(dartSource);
  final outSnapshot = p.join(tempDir.path, '$fileName.aot');
  final rawRecordedUses = p.join(tempDir.path, '$fileName.recorded_uses.json');
  final packageConfig = p.join(
    Directory.current.path,
    '.dart_tool',
    'package_config.json',
  );

  final result = await Process.run(Platform.resolvedExecutable, [
    'compile',
    'aot-snapshot',
    '--packages=$packageConfig',
    '--recorded-uses=$rawRecordedUses',
    '-o',
    outSnapshot,
    entryFile.path,
  ]);
  expect(
    result.exitCode,
    0,
    reason:
        'dart compile aot-snapshot failed:\n${result.stdout}\n${result.stderr}',
  );

  if (!filterToJni) {
    return Uri.file(rawRecordedUses);
  }

  final rawJson =
      jsonDecode(File(rawRecordedUses).readAsStringSync())
          as Map<String, Object?>;
  final recordings = Recordings.fromJson(rawJson);
  final filtered = recordings.filter(definitionPackageName: 'jni');
  final filteredFile = File(
    p.join(tempDir.path, '$fileName.jni_recorded_uses.json'),
  )..writeAsStringSync(jsonEncode(filtered.toJson()));
  return filteredFile.uri;
}

Future<String> _runLinkHook(Uri recordedUsesFile) async {
  late String emittedRules;
  await testProguardLinkHook(
    mainMethod: link_hook.main,
    recordedUsesFile: recordedUsesFile,
    check: (input, output) {
      expect(output.assets.proguard, hasLength(1));
      final asset = output.assets.proguard.single;
      expect(asset.package, input.packageName);
      expect(asset.name, 'jni.pro');
      emittedRules = File.fromUri(asset.file).readAsStringSync();
    },
  );
  return emittedRules;
}

Recordings _recordingsWithCalls(
  Map<DefinitionWithStaticCalls, List<CallReference>> calls,
) => Recordings(
  calls: calls,
  instances: const <DefinitionWithInstances, List<InstanceReference>>{},
);

const _typesLib = Library('package:jni/src/types.dart');
const _jClass = Class('JClass', _typesLib);
const _jClassForName = Method('forName', _jClass);
const _jClassMemberIds = Extension('JClassMemberIds', _typesLib);
const _ctorId = Method(
  'constructorId',
  _jClassMemberIds,
  isInstanceMember: true,
);
const _instanceMethodId = Method(
  'instanceMethodId',
  _jClassMemberIds,
  isInstanceMember: true,
);
const _staticMethodId = Method(
  'staticMethodId',
  _jClassMemberIds,
  isInstanceMember: true,
);
const _instanceFieldId = Method(
  'instanceFieldId',
  _jClassMemberIds,
  isInstanceMember: true,
);
const _staticFieldId = Method(
  'staticFieldId',
  _jClassMemberIds,
  isInstanceMember: true,
);
const _jniFindClass = Method(
  'findClass',
  Class('Jni', Library('package:jni/src/jni.dart')),
);
const _jImplementerAdd = Method(
  'add',
  Extension(
    'JImplementerExtension',
    Library('package:jni/src/jimplementer.dart'),
  ),
  isInstanceMember: true,
);

CallWithArguments _call(
  List<MaybeConstant> positional, [
  Map<String, MaybeConstant> named = const {},
]) => CallWithArguments(
  positionalArguments: positional,
  namedArguments: named,
  loadingUnit: const LoadingUnit('1'),
);

void main() {
  group('hook/link.dart no-op behavior', () {
    test('is a no-op when buildProguardAssets is false', () async {
      final tempDir = await Directory.systemTemp.createTemp('jni_link_noop_');
      addTearDown(() => tempDir.deleteSync(recursive: true));
      final usesFile = File(p.join(tempDir.path, 'uses.json'))
        ..writeAsStringSync(
          jsonEncode(
            _recordingsWithCalls({
              _jClassForName: [
                _call(const [StringConstant('com/example/Foo')]),
              ],
            }).toJson(),
          ),
        );

      await testProguardLinkHook(
        buildProguardAssets: false,
        recordedUsesFile: usesFile.uri,
        mainMethod: link_hook.main,
        check: (input, output) {
          expect(input.config.buildProguardAssets, isFalse);
          expect(output.assets.proguard, isEmpty);
          expect(output.assets.encodedAssets, isEmpty);
        },
      );
    });

    test('is a no-op when recordedUsesFile is null', () async {
      await testProguardLinkHook(
        mainMethod: link_hook.main,
        check: (input, output) {
          expect(input.config.buildProguardAssets, isTrue);
          expect(output.assets.proguard, isEmpty);
          expect(output.assets.encodedAssets, isEmpty);
        },
      );
    });
  });

  group('generateProguardRules unit tests', () {
    test(
      'formats primitives, arrays, inner classes, methods, fields, ctors',
      () {
        final rules = link_hook.generateProguardRules(
          _recordingsWithCalls({
            _jClassForName: [
              _call(const [StringConstant(r'com/example/Outer$Inner')]),
              _call(const [StringConstant('Lcom/example/DescriptorOnly;')]),
              _call(const [StringConstant('[[Lcom/example/ArrayElem;')]),
              _call(const [StringConstant('[I')]),
              _call(const [StringConstant('Z')]),
            ],
            _ctorId: [
              _call(const [
                StringConstant(r'com/example/Outer$Inner'),
                StringConstant('(ZBSCIJFD)V'),
              ]),
            ],
            _instanceMethodId: [
              _call(const [
                StringConstant(r'com/example/Outer$Inner'),
                StringConstant('transform'),
                StringConstant('([I[[Ljava/lang/String;)[Lcom/example/Result;'),
              ]),
            ],
            _staticMethodId: [
              _call(const [
                StringConstant(r'com/example/Outer$Inner'),
                StringConstant('create'),
                StringConstant('()Lcom/example/Outer\$Inner;'),
              ]),
            ],
            _instanceFieldId: [
              _call(const [
                StringConstant(r'com/example/Outer$Inner'),
                StringConstant('count'),
                StringConstant('I'),
              ]),
            ],
            _staticFieldId: [
              _call(const [
                StringConstant(r'com/example/Outer$Inner'),
                StringConstant('Companion'),
                StringConstant(r'Lcom/example/Outer$Inner$Companion;'),
              ]),
            ],
          }),
        );

        expect(rules, contains('-keep class com.example.ArrayElem\n'));
        expect(rules, contains('-keep class com.example.DescriptorOnly\n'));
        expect(
          rules,
          contains(
            '-keep,includedescriptorclasses class com.example.Outer\$Inner {\n'
            '  <init>(boolean, byte, short, char, int, long, float, double);\n'
            '  com.example.Result[] transform(int[], java.lang.String[][]);\n'
            '  int count;\n'
            '  static com.example.Outer\$Inner create();\n'
            '  static com.example.Outer\$Inner\$Companion Companion;\n'
            '}\n',
          ),
        );
      },
    );

    test('filters bootclasspath classes but keeps androidx and kotlin', () {
      final rules = link_hook.generateProguardRules(
        _recordingsWithCalls({
          _jClassForName: [
            _call(const [StringConstant('java/lang/String')]),
            _call(const [StringConstant('javax/net/ssl/SSLSocket')]),
            _call(const [StringConstant('android/content/Context')]),
            _call(const [StringConstant('dalvik/system/DexClassLoader')]),
            _call(const [
              StringConstant('androidx/core/app/NotificationCompat'),
            ]),
            _call(const [StringConstant('kotlin/Result')]),
          ],
        }),
      );

      expect(rules, isNot(contains('java.lang.String')));
      expect(rules, isNot(contains('javax.net.ssl.SSLSocket')));
      expect(rules, isNot(contains('android.content.Context')));
      expect(rules, isNot(contains('dalvik.system.DexClassLoader')));
      expect(
        rules,
        contains('-keep class androidx.core.app.NotificationCompat'),
      );
      expect(rules, contains('-keep class kotlin.Result'));
    });

    test('handles class-only, exact members, Jni.findClass, and proxies', () {
      final rules = link_hook.generateProguardRules(
        _recordingsWithCalls({
          _jClassForName: [
            _call(const [StringConstant('com/example/Exact')]),
            _call(const [StringConstant('com/example/ClassOnly')]),
            _call(const [StringConstant('com/example/DirectAndExact')]),
          ],
          _instanceMethodId: [
            _call(const [
              StringConstant('com/example/Exact'),
              StringConstant('run'),
              StringConstant('()V'),
            ]),
            _call(const [
              StringConstant('com/example/DirectAndExact'),
              StringConstant('run'),
              StringConstant('()V'),
            ]),
          ],
          _jniFindClass: [
            _call(const [StringConstant('com/example/Direct')]),
            _call(const [StringConstant('com/example/DirectAndExact')]),
          ],
          _jImplementerAdd: [
            _call(
              const [StringConstant('com.example.ChildIface')],
              const {
                'superInterfaces': ListConstant([
                  StringConstant('com.example.ParentIface'),
                  StringConstant('java.lang.AutoCloseable'),
                ]),
              },
            ),
            _call(
              const [StringConstant('com.example.RootIface')],
              const {'superInterfaces': ListConstant([])},
            ),
          ],
        }),
      );

      expect(rules, contains('-keep class com.example.ClassOnly\n'));
      expect(
        rules,
        contains(
          '-keep,includedescriptorclasses class com.example.Exact {\n'
          '  void run();\n'
          '}\n',
        ),
      );
      expect(
        rules,
        contains(
          '-keep,includedescriptorclasses class com.example.DirectAndExact { *; }',
        ),
      );
      expect(
        rules,
        contains(
          '-keep,includedescriptorclasses class com.example.Direct { *; }',
        ),
      );
      expect(
        rules,
        contains(
          '-keep,includedescriptorclasses class com.example.ChildIface { *; }',
        ),
      );
      expect(
        rules,
        contains(
          '-keep,includedescriptorclasses class com.example.ParentIface { *; }',
        ),
      );
      expect(
        rules,
        contains(
          '-keep,includedescriptorclasses class com.example.RootIface { *; }',
        ),
      );
      expect(rules, isNot(contains('java.lang.AutoCloseable')));
    });

    test(
      'throws BuildError on non-constant calls, tear-offs, and missing superInterfaces',
      () async {
        final badRecordings = _recordingsWithCalls({
          _jClassForName: [
            _call(const [NonConstant()]),
            const CallTearoff(loadingUnit: LoadingUnit('1')),
          ],
          _instanceMethodId: [
            _call(const [
              StringConstant('com/example/A'),
              NonConstant(),
              StringConstant('()V'),
            ]),
          ],
          _jImplementerAdd: [
            _call(
              const [StringConstant('com.example.I')],
              const {'superInterfaces': NonConstant()},
            ),
          ],
        });

        expect(
          () => link_hook.generateProguardRules(badRecordings),
          throwsA(
            isA<BuildError>().having(
              (e) => e.message,
              'message',
              allOf(
                contains('4 non-constant JNI lookup(s)'),
                contains('JClass.forNameDynamic'),
                contains('JClass.instanceMethodIdDynamic'),
                contains('JImplementer.add'),
              ),
            ),
          ),
        );

        // Verify the hook exits with BuildError's exit code when invoked via link().
        final tempDir = await Directory.systemTemp.createTemp('jni_link_fail_');
        addTearDown(() => tempDir.deleteSync(recursive: true));
        final usesFile = File(p.join(tempDir.path, 'bad_uses.json'))
          ..writeAsStringSync(jsonEncode(badRecordings.toJson()));

        await expectLater(
          () => IOOverrides.runZoned(
            () => testProguardLinkHook(
              mainMethod: link_hook.main,
              recordedUsesFile: usesFile.uri,
              check: expectAsync2((_, _) {}, count: 0),
            ),
            exit: (code) => throw _HookExit(code),
          ),
          throwsA(isA<_HookExit>().having((e) => e.exitCode, 'exitCode', 1)),
        );
      },
    );

    test('throws FormatException on malformed JNI descriptors', () {
      for (final badMethod in [
        'V',
        '(I',
        '(I)Vextra',
        '(Lno/semi)V',
        '(L;)V',
        '(Q)V',
        '([)V',
      ]) {
        expect(
          () => link_hook.generateProguardRules(
            _recordingsWithCalls({
              _instanceMethodId: [
                _call([
                  const StringConstant('com/example/Bad'),
                  const StringConstant('m'),
                  StringConstant(badMethod),
                ]),
              ],
            }),
          ),
          throwsFormatException,
          reason: 'Expected FormatException for method descriptor "$badMethod"',
        );
      }

      expect(
        () => link_hook.generateProguardRules(
          _recordingsWithCalls({
            _instanceFieldId: [
              _call(const [
                StringConstant('com/example/Bad'),
                StringConstant('f'),
                StringConstant('II'),
              ]),
            ],
          }),
        ),
        throwsFormatException,
      );
    });
  });

  // These tests shell out to `Platform.resolvedExecutable` (`dart compile
  // aot-snapshot --recorded-uses`), which is only available when running under
  // JIT (`kernel` / `source`), not when compiled with `-c cli` or `-c exe`.
  group('end-to-end AOT compiler + link hook integration', testOn: 'kernel || source', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('jni_aot_e2e_');
    });

    tearDown(() {
      tempDir.deleteSync(recursive: true);
    });

    test(
      'keeps only reachable exact members, types, nested arrays, and proxies',
      () async {
        final usesFile = await _compileWithRecordedUses(tempDir, r'''
import 'dart:ffi';
import 'dart:isolate';

import 'package:jni/_internal.dart' as jni$_;
import 'package:jni/jni.dart' as jni$_;

final class _UsedClient {
  static final _class = jni$_.JClass.forName(r'com/example/UsedClient');
  static final _ctor = _class.constructorId(
    r'com/example/UsedClient',
    r'(Ljava/lang/String;)V',
  );
  static final _execute = _class.instanceMethodId(
    r'com/example/UsedClient',
    r'execute',
    r'(Lcom/example/Request;)Lcom/example/Response;',
  );
  static final _inherited = _class.instanceMethodId(
    r'com/example/BaseInterface',
    r'close',
    r'()V',
  );
  static final _tag = _class.staticFieldId(
    r'com/example/UsedClient',
    r'TAG',
    r'Ljava/lang/String;',
  );
  static final _unusedMethod = _class.instanceMethodId(
    r'com/example/UsedClient',
    r'unusedMethod',
    r'()V',
  );
  static final _unusedField = _class.instanceFieldId(
    r'com/example/UsedClient',
    r'unusedField',
    r'I',
  );

  static Object useIt() => [_ctor, _execute, _inherited, _tag];
  static Object deadCode() => [_unusedMethod, _unusedField];
}

final class _UnusedService {
  static final _class = jni$_.JClass.forName(r'com/example/UnusedService');
  static final _ping = _class.staticMethodId(
    r'com/example/UnusedService',
    r'ping',
    r'()V',
  );
  static Object? ping() => _ping;
}

final class _TypeOnly$Type$ extends jni$_.JType<jni$_.JObject> {
  const _TypeOnly$Type$();

  @override
  String get signature => r'Lcom/example/TypeCheckedOnly;';

  @override
  jni$_.JClass get jClass =>
      jni$_.JClass.forName(r'com/example/TypeCheckedOnly');
}

final class _ArrayElem$Type$ extends jni$_.JType<jni$_.JObject> {
  const _ArrayElem$Type$();

  @override
  String get signature => r'Lcom/example/NestedArrayElement;';

  @override
  jni$_.JClass get jClass =>
      jni$_.JClass.forName(r'com/example/NestedArrayElement');
}

jni$_.JObjectPtr _dummyInvoke(
  int port,
  jni$_.JObjectPtr desc,
  jni$_.JObjectPtr args,
) => jni$_.nullptr;

void main(List<String> args) {
  if (args.contains('run')) {
    print(_UsedClient.useIt());
    print(const _TypeOnly$Type$().jClass);
    print(
      jni$_.JArray.type(jni$_.JArray.type(const _ArrayElem$Type$())).jClass,
    );
    // Built-in JType subclasses (including core_bindings.dart) override jClass.
    print(jni$_.JObject.type.jClass);
    print(jni$_.JClass.type.jClass);
    print(jni$_.JString.type.jClass);
    print(jni$_.JBuffer.type.jClass);
    print(jni$_.JByteBuffer.type.jClass);
    print(jni$_.JIntArray.type.jClass);
    // Explicit dynamic opt-outs must not fail the link hook or emit rules.
    final dynClass = jni$_.JClass.forNameDynamic(args.first);
    print(dynClass.instanceMethodIdDynamic(args.first, args.last));
    print(jni$_.Jni.findClassDynamic(args.first));

    final implementer = jni$_.JImplementer();
    final port = RawReceivePort();
    implementer.add(
      r'com.example.ProxyChild',
      port,
      Pointer.fromFunction(_dummyInvoke),
      const [],
      superInterfaces: const [
        r'com.example.ProxyParent',
        r'com.example.ProxyRoot',
      ],
    );
  }
}
''');

        final rules = await _runLinkHook(usesFile);

        expect(
          rules,
          contains(
            '-keep,includedescriptorclasses class com.example.UsedClient {\n'
            '  <init>(java.lang.String);\n'
            '  com.example.Response execute(com.example.Request);\n'
            '  static java.lang.String TAG;\n'
            '}\n',
          ),
        );
        expect(
          rules,
          contains(
            '-keep,includedescriptorclasses class com.example.BaseInterface {\n'
            '  void close();\n'
            '}\n',
          ),
        );
        expect(rules, contains('-keep class com.example.TypeCheckedOnly\n'));
        expect(rules, contains('-keep class com.example.NestedArrayElement\n'));
        expect(
          rules,
          contains(
            '-keep,includedescriptorclasses class com.example.ProxyChild { *; }',
          ),
        );
        expect(
          rules,
          contains(
            '-keep,includedescriptorclasses class com.example.ProxyParent { *; }',
          ),
        );
        expect(
          rules,
          contains(
            '-keep,includedescriptorclasses class com.example.ProxyRoot { *; }',
          ),
        );

        expect(rules, isNot(contains('UnusedService')));
        expect(rules, isNot(contains('unusedMethod')));
        expect(rules, isNot(contains('unusedField')));
        expect(rules, isNot(contains('kotlin.')));
      },
    );

    test(
      'tree-shakes kotlin.dart helpers per reachable suspend usage',
      () async {
        final callOnlyUses = await _compileWithRecordedUses(tempDir, r'''
import 'package:jni/_internal.dart' as jni$_;

void main(List<String> args) {
  if (args.contains('suspend')) {
    print([
      jni$_.coroutineSingletonsClass,
      jni$_.result$Class,
      jni$_.resultValueField,
      jni$_.result$FailureClass,
      jni$_.failureExceptionField,
    ]);
  }
}
''', fileName: 'suspend_call.dart');
        final callOnlyRules = await _runLinkHook(callOnlyUses);

        expect(
          callOnlyRules,
          contains(
            '-keep class kotlin.coroutines.intrinsics.CoroutineSingletons\n',
          ),
        );
        expect(
          callOnlyRules,
          contains(
            '-keep,includedescriptorclasses class kotlin.Result {\n'
            '  java.lang.Object value;\n'
            '}\n',
          ),
        );
        expect(
          callOnlyRules,
          contains(
            '-keep,includedescriptorclasses class kotlin.Result\$Failure {\n'
            '  java.lang.Throwable exception;\n'
            '}\n',
          ),
        );
        expect(callOnlyRules, isNot(contains('kotlin.Unit')));
        expect(callOnlyRules, isNot(contains('IntrinsicsKt')));

        final implUses = await _compileWithRecordedUses(tempDir, r'''
import 'package:jni/_internal.dart' as jni$_;

void main(List<String> args) {
  if (args.contains('impl')) {
    final cont = jni$_.KotlinContinuation.fromReference(jni$_.jNullReference);
    print(cont.resumeWithVoidFuture(Future<void>.value()));
  }
}
''', fileName: 'suspend_impl.dart');
        final implRules = await _runLinkHook(implUses);

        expect(
          implRules,
          contains(
            '-keep,includedescriptorclasses class kotlin.Unit {\n'
            '  static kotlin.Unit INSTANCE;\n'
            '}\n',
          ),
        );
        expect(
          implRules,
          contains(
            '-keep,includedescriptorclasses class '
            'kotlin.coroutines.intrinsics.IntrinsicsKt {\n'
            '  static java.lang.Object getCOROUTINE_SUSPENDED();\n'
            '}\n',
          ),
        );
        expect(
          implRules,
          contains(
            '-keep,includedescriptorclasses class '
            'kotlin.coroutines.Continuation {\n'
            '  void resumeWith(java.lang.Object);\n'
            '}\n',
          ),
        );
        expect(
          implRules,
          contains(
            '-keep,includedescriptorclasses class kotlin.Result\$Failure {\n'
            '  <init>(java.lang.Throwable);\n'
            '}\n',
          ),
        );
      },
    );

    test(
      'fails link hook when a non-constant argument slips past analyzer',
      () async {
        final usesFile = await _compileWithRecordedUses(tempDir, r'''
import 'package:jni/jni.dart';

void main(List<String> args) {
  if (args.contains('run')) {
    // ignore: non_const_argument_for_const_parameter
    print(JClass.forName(args.first));
  }
}
''', fileName: 'non_const.dart');

        final recordings = Recordings.fromJson(
          jsonDecode(File.fromUri(usesFile).readAsStringSync())
              as Map<String, Object?>,
        );
        expect(
          () => link_hook.generateProguardRules(recordings),
          throwsA(
            isA<BuildError>().having(
              (e) => e.message,
              'message',
              contains('JClass.forName requires a compile-time constant'),
            ),
          ),
        );
      },
    );

    test(
      'full pipeline: jnigen DartGenerator -> AOT compile -> hook/link.dart',
      () async {
        final voidType = jnigen.PrimitiveType.fromJson(const {'name': 'void'});
        final rootIface = jnigen.ClassDecl(
          declKind: jnigen.DeclKind.interfaceKind,
          binaryName: 'com.example.BaseCallback',
          modifiers: {'public', 'interface', 'abstract'},
          methods: [
            jnigen.Method(
              name: 'onBase',
              returnType: voidType.clone(),
              modifiers: {'public', 'abstract'},
            ),
          ],
        );
        final childIface = jnigen.ClassDecl(
          declKind: jnigen.DeclKind.interfaceKind,
          binaryName: 'com.example.ChildCallback',
          modifiers: {'public', 'interface', 'abstract'},
          interfaces: [
            jnigen.DeclaredType(binaryName: 'com.example.BaseCallback'),
          ],
        );
        final service = jnigen.ClassDecl(
          declKind: jnigen.DeclKind.classKind,
          binaryName: 'com.example.Service',
          modifiers: {'public'},
          interfaces: [
            jnigen.DeclaredType(binaryName: 'com.example.ChildCallback'),
          ],
          methods: [
            jnigen.Method(
              name: '<init>',
              returnType: voidType.clone(),
              modifiers: {'public'},
            ),
            jnigen.Method(
              name: 'start',
              returnType: voidType.clone(),
              modifiers: {'public'},
            ),
            jnigen.Method(
              name: 'unusedStop',
              returnType: voidType.clone(),
              modifiers: {'public'},
            ),
          ],
        );
        final deadClass = jnigen.ClassDecl(
          declKind: jnigen.DeclKind.classKind,
          binaryName: 'com.example.DeadClass',
          modifiers: {'public'},
          methods: [
            jnigen.Method(
              name: 'neverCalled',
              returnType: voidType.clone(),
              modifiers: {'public', 'static'},
            ),
          ],
        );
        final onlyTypeChecked = jnigen.ClassDecl(
          declKind: jnigen.DeclKind.classKind,
          binaryName: 'com.example.Marker',
          modifiers: {'public'},
        );

        final bindingsFile = File(p.join(tempDir.path, 'gen_bindings.dart'));
        final classes = jnigen.Classes({
          for (final decl in [
            rootIface,
            childIface,
            service,
            deadClass,
            onlyTypeChecked,
          ])
            decl.binaryName: decl,
        });
        final config = JniGenerator(
          input: Input(classes: classes.decls.keys.toList()),
          output: Output(
            dart: DartOutput(
              path: bindingsFile.uri,
              structure: OutputStructure.singleFile,
            ),
          ),
        );
        classes.accept(Excluder(config));
        await classes.accept(Linker(config));
        classes.accept(Renamer(config));
        await classes.accept(DartGenerator(config));

        final usesFile = await _compileWithRecordedUses(tempDir, '''
import 'package:jni/jni.dart';

import 'gen_bindings.dart';

void main(List<String> args) {
  if (args.contains('run')) {
    final s = Service();
    s.start();
    s.onBase();
    print(s.isA(Marker.type));
    ChildCallback.implement(\$ChildCallback(onBase: () {}));
  }
}
''', fileName: 'jnigen_pipeline_main.dart');
        final rules = await _runLinkHook(usesFile);

        expect(
          rules,
          contains(
            '-keep,includedescriptorclasses class com.example.Service {\n'
            '  <init>();\n'
            '  void start();\n'
            '}\n',
          ),
        );
        expect(rules, contains('-keep class com.example.Marker\n'));
        expect(
          rules,
          contains(
            '-keep,includedescriptorclasses class com.example.ChildCallback { *; }',
          ),
        );
        expect(
          rules,
          contains(
            '-keep,includedescriptorclasses class com.example.BaseCallback { *; }',
          ),
        );
        expect(rules, isNot(contains('unusedStop')));
        expect(rules, isNot(contains('DeadClass')));
      },
    );
  });
}
