// Copyright (c) 2025, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';

import 'package:ffigen/ffigen.dart' as fg;
import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:swift2objc/swift2objc.dart' as swift2objc;

import 'config.dart';
import 'util.dart';

extension SwiftGenGenerator on SwiftGenerator {
  List<swift2objc.InputConfig> get _swift2objcConfigs =>
      inputs.map((input) => input.swift2ObjCConfig).nonNulls.toList();

  Future<void> generate({required Logger? logger, Uri? tempDirectory}) async {
    logger ??= Logger.detached('dev/null')..level = Level.OFF;
    tempDirectory ??= createTempDirectory();
    final absTempDir = p.absolute(tempDirectory.toFilePath());
    final objcHeader = p.join(absTempDir, '${output.module}.h');
    Directory(absTempDir).createSync(recursive: true);
    final swift2objcConfigs = _swift2objcConfigs;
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
    }
    await _generateObjCFile(objcHeader, absTempDir, output.swiftWrapperFile);
    await _generateDartFile(logger, objcHeader, swift2objcResult);
  }

  /// Parses the configured Swift inputs and dumps the public API AST in a
  /// concise, greppable format.
  ///
  /// When any [SwiftFileInput] or [SwiftModuleInput] inputs are present, dumps
  /// their Swift public AST via `swift2objc`. When only
  /// [ObjCCompatibleSwiftFileInput] inputs are present, emits the Objective-C
  /// header and dumps its Objective-C APIs via `ffigen`.
  Future<String> dumpApi({Logger? logger, Uri? tempDirectory}) async {
    logger ??= Logger.detached('dev/null')..level = Level.OFF;
    final ownsTempDir = tempDirectory == null;
    tempDirectory ??= createTempDirectory();
    final absTempDir = p.absolute(tempDirectory.toFilePath());
    Directory(absTempDir).createSync(recursive: true);
    try {
      final swift2objcConfigs = _swift2objcConfigs;
      if (swift2objcConfigs.isNotEmpty) {
        return await _createSwift2ObjCGenerator(
          swift2objcConfigs,
          absTempDir,
          outputFile: Uri.file(p.join(absTempDir, 'dump_api_unused.swift')),
        ).dumpApi(logger: logger);
      }
      final objcHeader = p.join(absTempDir, '${output.module}.h');
      await _generateObjCFile(objcHeader, absTempDir, null);
      return await _createFfiGenerator(objcHeader).dumpApi(logger: logger);
    } finally {
      if (ownsTempDir) {
        Directory(absTempDir).deleteSync(recursive: true);
      }
    }
  }

  swift2objc.Swift2ObjCGenerator _createSwift2ObjCGenerator(
    List<swift2objc.InputConfig> swift2objcConfigs,
    String absTempDir, {
    required Uri outputFile,
    String? preamble,
    List<swift2objc.Visitor> visitors = const [],
  }) => swift2objc.Swift2ObjCGenerator(
    inputs: swift2objcConfigs,
    visitors: visitors,
    outputFile: outputFile,
    tempDir: Uri.directory(absTempDir),
    preamble: preamble,
    target: target.triple,
    sdk: target.sdk,
  );

  Future<swift2objc.Swift2ObjCResult> _generateObjCSwiftFile(
    List<swift2objc.InputConfig> swift2objcConfigs,
    Logger logger,
    String absTempDir,
    SwiftWrapperFile swiftWrapperFile,
  ) => _createSwift2ObjCGenerator(
    swift2objcConfigs,
    absTempDir,
    outputFile: swiftWrapperFile.path,
    preamble: swiftWrapperFile.preamble,
    visitors: visitors,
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
    final generator = _createFfiGenerator(
      objcHeader,
      swift2objcResult: swift2objcResult,
    );
    await generator.generate(logger: logger);
  }

  fg.FfiGenerator _createFfiGenerator(
    String objcHeader, {
    swift2objc.Swift2ObjCResult? swift2objcResult,
  }) => fg.FfiGenerator(
    output: fg.Output(
      dart: fg.DartOutput(path: output.dartFile),
      objectiveCFile: output.objectiveCFile,
      preamble: output.preamble ?? '',
      style: fg.NativeExternalBindings(assetId: output.assetId),
    ),
    objectiveC: fg.ObjectiveC(
      externalVersions: ffigen.objectiveC.externalVersions,
    ),
    visitors: [
      if (swift2objcResult != null) _createBridgeVisitor(swift2objcResult),
      ...ffigen.visitors,
      fg.Visitor(
        objCInterface: (node) => node.module ??= output.module,
        objCProtocol: (node) => node.module ??= output.module,
      ),
    ],
    input: fg.Input(
      entryPoints: [Uri.file(objcHeader)],
      compilerOptions: ['-Wno-nullability-completeness'],
      appendCompilerOptions: true,
    ),
  );
}

fg.Visitor _createBridgeVisitor(swift2objc.Swift2ObjCResult result) {
  final classesByObjCName = {for (final c in result.classes) c.objCName: c};
  return fg.Visitor(
    objCInterface: (node) {
      final meta = classesByObjCName[node.originalName];
      if (meta == null) return;
      if (!meta.isStub) {
        node.isIncluded = true;
      }
      if (meta.dartName != meta.objCName) {
        node.name = meta.dartName;
      }
    },
    objCCategory: (node) {
      if (result.extensionTargetObjCNames.contains(
        node.interface.originalName,
      )) {
        node.isIncluded = true;
      }
    },
    objCMethod: (node) {
      // Property setters share their Symbol with the corresponding getter in
      // ffigen, so renaming the getter already renames both.
      if (node.isPropertySetter) return;
      final parentName = switch (node.parent) {
        final fg.ObjCInterface i => i.originalName,
        final fg.ObjCCategory c => c.interface.originalName,
        _ => null,
      };
      final renamed =
          classesByObjCName[parentName]?.memberRenames[node.selector];
      if (renamed != null) {
        node.name = renamed;
      }
    },
  );
}
