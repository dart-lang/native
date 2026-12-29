// Copyright (c) 2025, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';

import 'package:ffigen/ffigen.dart' as fg;
import 'package:logging/logging.dart';
import 'package:meta/meta.dart';
import 'package:path/path.dart' as p;
import 'package:swift2objc/swift2objc.dart' as swift2objc;

import 'config.dart';
import 'util.dart';

extension SwiftGenGenerator on SwiftGenerator {
  Future<void> generate({required Logger? logger, Uri? tempDirectory}) async {
    logger ??= Logger.detached('dev/null')..level = Level.OFF;
    if (tempDirectory != null) {
      return _generate(logger, tempDirectory);
    }
    final tempDir = createTempDirectory();
    try {
      await _generate(logger, tempDir);
    } finally {
      Directory.fromUri(tempDir).deleteSync(recursive: true);
    }
  }

  Future<void> _generate(Logger logger, Uri tempDirectory) async {
    final absTempDir = p.absolute(tempDirectory.toFilePath());
    final objcHeaderUri =
        output.objectiveCHeaderFile ??
        output.objectiveCFile.resolve('${output.module}.h');
    final objcHeader = p.absolute(objcHeaderUri.toFilePath());
    Directory(absTempDir).createSync(recursive: true);
    final swift2objcConfigs = inputs
        .map((input) => input.swift2ObjCConfig)
        .nonNulls
        .toList();
    swift2objc.Swift2ObjCResult? swift2objcResult;
    if (swift2objcConfigs.isNotEmpty) {
      final swiftWrapperFile = output.swiftWrapperFile;
      if (swiftWrapperFile == null) {
        throw ArgumentError(
          'If any of the input Swift APIs require an Objective-C '
          'compatibility wrapper, output.swiftWrapperFile must not be null',
        );
      }
      swift2objcResult = await _generateObjCSwiftFile(
        swift2objcConfigs,
        logger,
        absTempDir,
        swiftWrapperFile,
      );
    } else if (ffigen.visitors.isEmpty) {
      logger.severe(
        'No visitors were provided. Top-level declarations from '
        'ObjCCompatibleSwiftFileInput are excluded by default, so no bindings '
        'will be generated. Provide at least one Visitor in `ffigen.visitors` '
        'that sets `isIncluded = true` to include declarations.',
      );
    }
    File(objcHeader).parent.createSync(recursive: true);
    await _generateObjCFile(objcHeader, absTempDir, output.swiftWrapperFile);
    await _generateDartFile(logger, objcHeader, swift2objcResult);
    // FFIgen only writes the ObjC file if the bindings need it.
    if (!File.fromUri(output.objectiveCFile).existsSync()) {
      File(objcHeader).deleteSync();
    }
  }

  Future<swift2objc.Swift2ObjCResult> _generateObjCSwiftFile(
    List<swift2objc.InputConfig> swift2objcConfigs,
    Logger logger,
    String absTempDir,
    SwiftWrapperFile swiftWrapperFile,
  ) => swift2objc.Swift2ObjCGenerator(
    inputs: swift2objcConfigs,
    visitors: visitors,
    outputFile: swiftWrapperFile.path,
    tempDir: Uri.directory(absTempDir),
    preamble: swiftWrapperFile.preamble,
    target: target.triple,
    sdk: target.sdk,
  ).generate(logger: logger);

  Future<void> _generateObjCFile(
    String objcHeader,
    String absTempDir,
    SwiftWrapperFile? swiftWrapperFile,
  ) => run('swiftc', [
    '-c',
    for (final input in inputs)
      for (final uri in input.files) p.absolute(uri.toFilePath()),
    if (swiftWrapperFile != null)
      p.absolute(swiftWrapperFile.path.toFilePath()),
    '-module-name',
    output.module,
    '-emit-objc-header-path',
    objcHeader,
    '-target',
    target.triple,
    '-sdk',
    p.absolute(target.sdk.toFilePath()),
  ], absTempDir);

  Future<void> _generateDartFile(
    Logger logger,
    String objcHeader,
    swift2objc.Swift2ObjCResult? swift2objcResult,
  ) async {
    final headerDecls = parseSwiftModuleObjCHeader(
      File(objcHeader).readAsStringSync(),
    );
    final generator = fg.FfiGenerator(
      output: fg.Output(
        dart: fg.DartOutput(path: output.dartFile),
        objectiveCFile: output.objectiveCFile,
        preamble: output.preamble ?? '',
        style: fg.NativeExternalBindings(assetId: output.assetId),
      ),
      objectiveC: fg.ObjectiveC(
        externalVersions: ffigen.externalVersions,
        target: target.triple,
        sdk: target.sdk,
        enableModules: true,
      ),
      visitors: [
        fg.Visitor(
          objCInterface: (node) {
            if (headerDecls.interfaces.contains(node.originalName)) {
              node.module ??= output.module;
            }
            if (swift2objcResult != null &&
                swift2objcResult.includedInterfaces.contains(
                  node.originalName,
                )) {
              node.isIncluded = true;
            }
          },
          objCProtocol: (node) {
            if (headerDecls.protocols.contains(node.originalName)) {
              node.module ??= output.module;
            }
          },
          objCCategory: (node) {
            if (swift2objcResult != null &&
                swift2objcResult.includedExtensionTargets.contains(
                  node.interface.originalName,
                )) {
              node.isIncluded = true;
            }
          },
        ),
        ...ffigen.visitors,
      ],
      input: fg.Input(entryPoints: [Uri.file(objcHeader)]),
    );
    await generator.generate(logger: logger);
  }
}

// Matches Swift-module-scoped Objective-C classes and protocols emitted by
// `swiftc -emit-objc-header-path`. Classes and protocols annotated with
// `@objc(CustomName)` use `SWIFT_CLASS_NAMED` / `SWIFT_PROTOCOL_NAMED`, and
// those annotated with `@_objcRuntimeName(CustomName)` emit a non-mangled
// runtime name without the `_Tt` prefix; neither carries a Swift module prefix
// at runtime, so both are excluded.
final _swiftClassPattern = RegExp(
  r'^(?:SWIFT_CLASS|SWIFT_RESILIENT_CLASS)\("_Tt[^"]*"\)[^\n]*\n'
  r'[ \t]*@interface\s+(\w+)',
  multiLine: true,
);
final _swiftProtocolPattern = RegExp(
  r'^SWIFT_PROTOCOL\("_Tt[^"]*"\)[^\n]*\n'
  r'[ \t]*@protocol\s+(\w+)',
  multiLine: true,
);

/// Extracts the Objective-C names of Swift-module-scoped classes and protocols
/// declared in a header generated by `swiftc -emit-objc-header-path`.
@visibleForTesting
({Set<String> interfaces, Set<String> protocols}) parseSwiftModuleObjCHeader(
  String headerContent,
) => (
  interfaces: {
    for (final match in _swiftClassPattern.allMatches(headerContent))
      match.group(1)!,
  },
  protocols: {
    for (final match in _swiftProtocolPattern.allMatches(headerContent))
      match.group(1)!,
  },
);
