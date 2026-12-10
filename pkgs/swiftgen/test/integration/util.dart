// Copyright (c) 2025, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';

import 'package:ffigen/ffigen.dart' as fg;
import 'package:logging/logging.dart';
import 'package:native_test_helpers/native_test_helpers.dart';
import 'package:path/path.dart' as path;
import 'package:swiftgen/src/util.dart';
import 'package:swiftgen/swiftgen.dart';
import 'package:test/test.dart';

String pkgDir = findPackageRoot('swiftgen').toFilePath();

Future<Target> hostTarget = Target.host();

// There are language features that aren't supported in Swift2ObjC yet, but that
// we want to test in SwiftGen. So for now we write @objc annotated bindings for
// these features. As each of these features is supported, migrate the test to
// stop using hand-written @objc annotations.
// TODO(https://github.com/dart-lang/native/issues/1669): callbacks
// TODO(https://github.com/dart-lang/native/issues/1828): protocols
const objCCompatibleTests = {'callbacks', 'protocols'};

class TestGenerator {
  final String name;
  late final String testDir;
  late final String tempDir;
  late final String inputFile;
  late final String wrapperFile;
  late final String outputFile;
  late final String outputObjCFile;
  late final String objInputFile;
  late final String objWrapperFile;
  late final String objObjCFile;
  late final String dylibFile;
  late final String actualOutputFile;
  final bool isObjCCompatible;

  static List<Visitor> _visitorsForTest(String name) => switch (name) {
    'visitors' => [
      Visitor(
        swiftClass: (node) {
          switch (node.originalName) {
            case 'FilteredCounter':
              node.isIncluded = true;
              node.name = 'Counter';
            case 'StubbedTarget':
              // Left excluded (stubbed via makeTarget & explicit extension),
              // but still renamed to drop the Wrapper suffix.
              node.name = node.originalName;
            case 'NoExtTarget':
              node.isIncluded = true;
              node.includeExtensions = false;
              node.name = node.originalName;
          }
        },
        struct: (node) {
          if (node.originalName == 'Point') {
            node.isIncluded = true;
            node.name = node.originalName;
          }
        },
        enumClass: (node) {
          if (node.originalName == 'Status') {
            node.isIncluded = true;
            node.name = node.originalName;
          }
        },
        extension: (node) {
          if (node.extendedType.originalName == 'StubbedTarget') {
            node.isIncluded = true;
          }
        },
        property: (node) {
          if (node.parent case final SwiftClass c
              when c.originalName == 'FilteredCounter') {
            if (node.originalName == 'value') {
              node.name = 'count';
            } else if (node.originalName == 'secret') {
              node.isIncluded = false;
            }
          }
        },
        initializer: (node) {
          if (node.parent case final SwiftClass c
              when c.originalName == 'FilteredCounter') {
            node.name = 'createWithInitial';
          }
        },
        method: (node) {
          if (node.parent case final SwiftClass c
              when c.originalName == 'FilteredCounter') {
            if (node.originalName == 'add') {
              node.name = 'increment';
              node.params.single.name = 'by';
            } else if (node.originalName == 'genericUnsupported') {
              node.isIncluded = false;
            }
          }
        },
        enumCase: (node) {
          switch (node.originalName) {
            case 'ok':
              node.name = 'success';
            case 'code':
              node.name = 'withCode';
            case 'hidden':
              node.isIncluded = false;
          }
        },
        global: (node) {
          if (node.originalName == 'globalCounter') {
            node.isIncluded = true;
            node.name = node.originalName;
          }
        },
        func: (node) {
          if (node.originalName == 'doubleIt') {
            node.isIncluded = true;
            node.name = node.originalName;
          }
        },
      ),
    ],
    _ => [
      Visitor(
        swiftClass: (node) {
          if (node.originalName.startsWith('Test')) {
            node.isIncluded = true;
          }
        },
        struct: (node) {
          if (node.originalName.startsWith('Test')) {
            node.isIncluded = true;
          }
        },
        enumClass: (node) {
          if (node.originalName.startsWith('Test')) {
            node.isIncluded = true;
          }
        },
      ),
    ],
  };

  static FfiGeneratorOptions _ffiOptionsForTest(
    String name, {
    required bool isObjCCompatible,
  }) {
    if (isObjCCompatible) {
      return FfiGeneratorOptions(
        visitors: [
          fg.Visitor(
            objCInterface: (node) {
              if (node.name.startsWith('Test')) {
                node.isIncluded = true;
              }
            },
            objCProtocol: (node) {
              if (node.name.startsWith('Test')) {
                node.isIncluded = true;
              }
            },
          ),
        ],
      );
    }
    if (name == 'visitors') {
      // Exercises ffigen.visitors running after the bridge visitor to rename
      // the generated SWIFT_EXTENSION category deterministically (avoiding
      // Swift's __LINE__-based category suffix).
      return FfiGeneratorOptions(
        visitors: [
          fg.Visitor(
            objCCategory: (node) {
              if (node.interface.originalName == 'StubbedTargetWrapper') {
                node.name = 'StubbedTargetExtra';
              }
            },
          ),
        ],
      );
    }
    return const FfiGeneratorOptions();
  }

  TestGenerator(this.name)
    : isObjCCompatible = objCCompatibleTests.contains(name) {
    testDir = path.absolute(path.join(pkgDir, 'test/integration'));
    tempDir = path.join(testDir, 'temp');
    inputFile = path.join(testDir, '$name.swift');
    wrapperFile = path.join(tempDir, '${name}_wrapper.swift');
    outputFile = path.join(tempDir, '${name}_output.dart');
    outputObjCFile = path.join(tempDir, '${name}_output.m');
    objInputFile = path.join(tempDir, '$name.o');
    objWrapperFile = path.join(tempDir, '${name}_wrapper.o');
    objObjCFile = path.join(tempDir, '${name}_output_m.o');
    dylibFile = path.join(tempDir, '$name.dylib');
    actualOutputFile = path.join(testDir, '${name}_bindings.dart');
  }

  Future<void> generateBindings([Target? target]) async {
    final copyrightYear = name == 'visitors' ? '2026' : '2025';
    await SwiftGenerator(
      target: target ?? await hostTarget,
      inputs: [
        isObjCCompatible
            ? ObjCCompatibleSwiftFileInput(files: [Uri.file(inputFile)])
            : SwiftFileInput(
                files: [Uri.file(inputFile)],
                tempModuleName: name,
              ),
      ],
      visitors: isObjCCompatible ? const [] : _visitorsForTest(name),
      output: Output(
        swiftWrapperFile: isObjCCompatible
            ? null
            : SwiftWrapperFile(path: Uri.file(wrapperFile)),
        module: name,
        dartFile: Uri.file(outputFile),
        objectiveCFile: Uri.file(outputObjCFile),
        preamble:
            '''
// Copyright (c) $copyrightYear, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

// coverage:ignore-file
''',
      ),
      ffigen: _ffiOptionsForTest(name, isObjCCompatible: isObjCCompatible),
    ).generate(
      logger: Logger.root..level = Level.SEVERE,
      tempDirectory: Uri.directory(tempDir),
    );
  }

  Future<void> generateAndVerifyBindings([Target? compileTarget]) async {
    // Run the generation pipeline. This produces the swift compatability
    // wrapper, and the ffigen wrapper.
    await generateBindings(compileTarget);

    expect(File(inputFile).existsSync(), isTrue);
    expect(File(wrapperFile).existsSync(), !isObjCCompatible);
    expect(File(outputFile).existsSync(), isTrue);

    // The generation pipeline also an obj file as a byproduct.
    expect(File(objInputFile).existsSync(), isTrue);

    final target = compileTarget ?? await hostTarget;
    await run('swiftc', [
      '-c',
      inputFile,
      if (!isObjCCompatible) wrapperFile,
      '-module-name',
      name,
      '-target',
      target.triple,
      '-sdk',
      path.absolute(target.sdk.toFilePath()),
    ], tempDir);

    final hasOutputObjCFile = File(outputObjCFile).existsSync();
    if (hasOutputObjCFile) {
      // We also need to compile outputObjCFile to an obj file.
      await run('clang', [
        '-x',
        'objective-c',
        '-fobjc-arc',
        '-c',
        outputObjCFile,
        '-fpic',
        '-target',
        target.triple,
        '-isysroot',
        path.absolute(target.sdk.toFilePath()),
        '-o',
        objObjCFile,
      ], tempDir);
      expect(File(objObjCFile).existsSync(), isTrue);
    }

    // Link all the obj files into a dylib.
    await run('clang', [
      '-shared',
      '-framework',
      'Foundation',
      '-target',
      target.triple,
      '-isysroot',
      path.absolute(target.sdk.toFilePath()),
      objInputFile,
      if (!isObjCCompatible) objWrapperFile,
      if (hasOutputObjCFile) objObjCFile,
      '-o',
      dylibFile,
    ], tempDir);
    expect(File(dylibFile).existsSync(), isTrue);

    // Expect that the bindings match.
    expect(
      File(outputFile).readAsStringSync(),
      File(actualOutputFile).readAsStringSync(),
    );
  }
}
