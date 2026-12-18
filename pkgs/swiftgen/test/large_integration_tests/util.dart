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
  required List<String> expectedSymbols,
  Visitor? visitor,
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

  var warnings = 0;
  var errors = 0;
  final logger = Logger.detached('swiftgen_$module')
    ..level = Level.WARNING
    ..onRecord.listen((record) {
      if (record.level == Level.WARNING) {
        warnings++;
      } else if (record.level >= Level.SEVERE) {
        errors++;
      }
      printOnFailure('${record.level.name}: ${record.message}');
    });

  var totalDecls = 0;
  var boundDecls = 0;
  var totalMembers = 0;
  var boundMembers = 0;

  void countDecl(bool isIncluded) {
    totalDecls++;
    if (isIncluded) boundDecls++;
  }

  void countMember(AstNode parent, bool isIncluded) {
    final parentIncluded = switch (parent) {
      final Compound c => c.isIncluded,
      final Extension e =>
        e.isIncluded ||
            (e.extendedType.isIncluded && e.extendedType.includeExtensions),
      _ => false,
    };
    totalMembers++;
    if (parentIncluded && isIncluded) boundMembers++;
  }

  final statsVisitor = Visitor(
    swiftClass: (node) => countDecl(node.isIncluded),
    struct: (node) => countDecl(node.isIncluded),
    enumClass: (node) => countDecl(node.isIncluded),
    func: (node) => countDecl(node.isIncluded),
    global: (node) => countDecl(node.isIncluded),
    property: (node) => countMember(node.parent, node.isIncluded),
    method: (node) => countMember(node.parent, node.isIncluded),
    initializer: (node) => countMember(node.parent, node.isIncluded),
    enumCase: (node) => countMember(node.parent, node.isIncluded),
  );

  await SwiftGenerator(
    target: resolvedTarget,
    inputs: [SwiftModuleInput(module: module)],
    visitors: [_defaultVisitor, ?visitor, statsVisitor],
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

  final wrapperLines = File(wrapperFile).readAsLinesSync();
  expect(wrapperLines, isNotEmpty);

  int pct(int bound, int total) =>
      total == 0 ? 0 : (bound * 100 / total).round();
  print(
    '$module: '
    'decls $boundDecls/$totalDecls (${pct(boundDecls, totalDecls)}%), '
    'members $boundMembers/$totalMembers '
    '(${pct(boundMembers, totalMembers)}%), '
    'wrapper ${wrapperLines.length} lines, '
    '$warnings warnings, '
    '$errors errors',
  );

  final dartCode = File(dartFile).readAsStringSync();
  expect(dartCode.trim(), isNotEmpty);
  for (final symbol in expectedSymbols) {
    expect(
      dartCode,
      contains('extension type $symbol._('),
      reason: 'Expected generated Dart bindings to declare "$symbol"',
    );
  }

  await _run(Platform.resolvedExecutable, [
    'analyze',
    '--fatal-infos',
    dartFile,
  ], workingDirectory: _pkgDir);

  if (File(objcFile).existsSync()) {
    await _run('clang', [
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
      '/dev/null',
    ], workingDirectory: tempDir.path);
  }
}

Future<void> _run(
  String executable,
  List<String> args, {
  required String workingDirectory,
}) async {
  final result = await Process.run(
    executable,
    args,
    workingDirectory: workingDirectory,
  );
  expect(
    result.exitCode,
    0,
    reason: '$executable failed:\n${result.stdout}\n${result.stderr}',
  );
}

/// Property names that collide with `NSObject` members on generated wrappers.
/// See https://github.com/dart-lang/native/issues/3921.
const _nsobjectConflictingProperties = {'description', 'debugDescription'};

/// Property names from `Error` / `LocalizedError` conformance extensions that
/// emit older availability annotations inside newer error types or duplicate
/// declarations.
const _localizedErrorProperties = {
  'localizedDescription',
  'errorDescription',
  'failureReason',
  'recoverySuggestion',
  'helpAnchor',
};

/// Default visitor that includes all declarations except known global
/// `swift2objc` workarounds.
final Visitor _defaultVisitor = Visitor(
  swiftClass: _includeCompound,
  struct: _includeCompound,
  enumClass: _includeCompound,
  func: (node) => node.isIncluded = true,
  global: (node) => node.isIncluded = true,
  initializer: (node) {
    // Synthesized memberwise struct initializers are `internal` in Swift and
    // not publicly accessible from external modules.
    // See https://github.com/dart-lang/native/issues/3922.
    if (node.usr.endsWith('-implicit_init')) {
      node.isIncluded = false;
    }
  },
  property: (node) {
    if (_nsobjectConflictingProperties.contains(node.originalName)) {
      node.isIncluded = false;
      return;
    }
    if (node.parent is Extension &&
        _localizedErrorProperties.contains(node.originalName)) {
      node.isIncluded = false;
    }
  },
);

void _includeCompound(Compound node) {
  if (!_hasCaselessEnumAncestor(node) && !_hasDoublyNestedTypes(node)) {
    node.isIncluded = true;
  }
}

/// Returns the fully qualified Swift name of [node] (e.g. `Outer.Inner`).
String qualifiedName(Compound node) {
  final parent = node.parent;
  return parent == null
      ? node.originalName
      : '${qualifiedName(parent)}.${node.originalName}';
}

/// Returns the fully qualified Swift name of the enclosing [Compound] for a
/// member's [parent] (either a [Compound] directly or an [Extension]'s
/// extended type), or `null` for non-compound parents.
String? ownerName(AstNode parent) => switch (parent) {
  final Compound c => qualifiedName(c),
  final Extension e => qualifiedName(e.extendedType),
  _ => null,
};

/// Returns true if [node] or any enclosing type is a caseless (uninhabited)
/// namespace enum.
///
/// `swift2objc` emits `var wrappedInstance: <Enum>` even for caseless enums
/// (and when they are stubbed as parents of nested types), which Swift rejects
/// with "getter with uninhabited return type".
bool _hasCaselessEnumAncestor(Compound node) {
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
bool _hasDoublyNestedTypes(Compound node) =>
    (node.parent != null && node.nestedDeclarations.isNotEmpty) ||
    node.parent?.parent != null;
