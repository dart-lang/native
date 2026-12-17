// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';

import 'package:ffigen/ffigen.dart' as fg;
import 'package:logging/logging.dart';
import 'package:native_test_helpers/native_test_helpers.dart';
import 'package:path/path.dart' as path;
import 'package:swiftgen/swiftgen.dart';
import 'package:test/test.dart';

final String _pkgDir = findPackageRoot('swiftgen').toFilePath();

final Future<Target> _hostTarget = Target.host();

/// Generates Swift wrapper and Dart bindings for an Apple framework [module]
/// and verifies that:
/// 1. `SwiftGenerator.generate` invokes `swiftc` to compile the generated Swift
///    wrapper cleanly and emit its Objective-C header.
/// 2. The generated Dart bindings contain [expectedSymbols] and pass
///    `dart analyze --fatal-infos`.
/// 3. If an Objective-C `.m` file is generated, it compiles cleanly with
///    `clang`.
Future<void> generateAndVerifyAppleFramework({
  required String module,
  required List<Visitor> visitors,
  required List<String> expectedSymbols,
  Target? target,
}) async {
  final tempRoot = Directory(
    path.join(_pkgDir, 'test', 'large_integration_tests', 'temp'),
  )..createSync(recursive: true);
  final tempDir = tempRoot.createTempSync('${module}_');
  addTearDown(() {
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  final wrapperModule = '${module}Wrapper';
  final wrapperFile = path.join(tempDir.path, '${module}_wrapper.swift');
  final dartFile = path.join(tempDir.path, '${module}_bindings.dart');
  final objcFile = path.join(tempDir.path, '${module}_bindings.m');
  final objcHeaderFile = path.join(tempDir.path, '$wrapperModule.h');
  final resolvedTarget = target ?? await _hostTarget;

  // Workaround for https://github.com/dart-lang/native/issues/3936:
  // `SwiftGenerator` passes `ffigen` all headers without filtering to only the
  // wrapper's generated `@interface`s, so read them lazily after `swiftc` emits
  // the header.
  late final generatedInterfaces = {
    for (final m in RegExp(
      r'^\s*@interface\s+(\w+)\s*:',
      multiLine: true,
    ).allMatches(File(objcHeaderFile).readAsStringSync()))
      m.group(1)!,
  };

  final logger = Logger.detached('swiftgen_$module')
    ..level = Level.WARNING
    ..onRecord.listen((record) {
      printOnFailure('${record.level.name}: ${record.message}');
    });

  await SwiftGenerator(
    target: resolvedTarget,
    inputs: [SwiftModuleInput(module: module)],
    visitors: visitors,
    output: Output(
      swiftWrapperFile: SwiftWrapperFile(path: Uri.file(wrapperFile)),
      module: wrapperModule,
      dartFile: Uri.file(dartFile),
      objectiveCFile: Uri.file(objcFile),
    ),
    ffigen: FfiGeneratorOptions(
      visitors: [
        fg.Visitor(
          objCInterface: (node) {
            if (generatedInterfaces.contains(node.originalName)) {
              node.isIncluded = true;
            }
          },
        ),
      ],
    ),
  ).generate(logger: logger, tempDirectory: Uri.directory(tempDir.path));

  final wrapper = File(wrapperFile);
  expect(wrapper.existsSync(), isTrue);
  expect(wrapper.readAsStringSync().trim(), isNotEmpty);

  final dart = File(dartFile);
  expect(dart.existsSync(), isTrue);
  final dartCode = dart.readAsStringSync();
  expect(dartCode.trim(), isNotEmpty);
  for (final symbol in expectedSymbols) {
    expect(
      dartCode,
      contains('extension type $symbol._('),
      reason: 'Expected generated Dart bindings to declare "$symbol"',
    );
  }

  final analyzeResult = await Process.run(Platform.resolvedExecutable, [
    'analyze',
    '--fatal-infos',
    dartFile,
  ], workingDirectory: _pkgDir);
  expect(
    analyzeResult.exitCode,
    0,
    reason:
        'dart analyze failed:\n'
        '${analyzeResult.stdout}\n${analyzeResult.stderr}',
  );

  final objc = File(objcFile);
  if (objc.existsSync()) {
    final objFile = path.join(tempDir.path, '${module}_bindings.o');
    final clangResult = await Process.run('clang', [
      '-x',
      'objective-c',
      '-fobjc-arc',
      '-fmodules',
      '-c',
      objcFile,
      '-fpic',
      '-target',
      resolvedTarget.triple,
      '-isysroot',
      path.absolute(resolvedTarget.sdk.toFilePath()),
      '-o',
      objFile,
    ], workingDirectory: tempDir.path);
    expect(
      clangResult.exitCode,
      0,
      reason: 'clang failed:\n${clangResult.stdout}\n${clangResult.stderr}',
    );
  }
}

/// Returns the fully qualified Swift name of [node] (e.g. `Outer.Inner`).
String qualifiedName(Compound node) {
  final parent = node.parent;
  return parent == null
      ? node.originalName
      : '${qualifiedName(parent)}.${node.originalName}';
}

/// Returns the enclosing [Compound] for a member's [parent] (either a
/// [Compound] directly or an [Extension]'s extended type).
Compound? enclosingCompound(AstNode parent) => switch (parent) {
  final Compound c => c,
  final Extension e => e.extendedType,
  _ => null,
};

/// Returns true if [node] or any enclosing type is a caseless (uninhabited)
/// namespace enum.
///
/// `swift2objc` emits `var wrappedInstance: <Enum>` even for caseless enums
/// (and when they are stubbed as parents of nested types), which Swift rejects
/// with "getter with uninhabited return type".
bool hasCaselessEnumAncestor(Compound node) {
  for (Compound? current = node; current != null; current = current.parent) {
    if (current is EnumClass && current.cases.isEmpty) return true;
  }
  return false;
}

/// Returns true if [node] is nested at depth >= 2 or is a depth-1 container
/// that holds depth-2 nested types.
///
/// Doubly-nested types (e.g. `Outer.Mid.Inner`) lose outer type qualification
/// in generated Swift (`Mid.Inner`). Excluding their depth-1 containers
/// prevents those depth-2 types from being pulled in as stubs.
/// See https://github.com/dart-lang/native/issues/1931.
bool hasDoublyNestedTypes(Compound node) =>
    (node.parent != null && node.nestedDeclarations.isNotEmpty) ||
    node.parent?.parent != null;

/// Returns true if [node] is a memberwise struct initializer synthesized by
/// `swift2objc`.
///
/// Synthesized memberwise initializers are `internal` in Swift and not
/// publicly accessible from external modules.
/// See https://github.com/dart-lang/native/issues/3922.
bool isImplicitStructInitializer(Initializer node) =>
    node.usr.endsWith('-implicit_init');
