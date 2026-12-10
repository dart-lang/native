// Copyright (c) 2024, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';

import 'package:logging/logging.dart';
import 'package:path/path.dart' as path;

import 'ast/_core/interfaces/declaration.dart';
import 'config.dart';
import 'context.dart';
import 'generator/generator.dart';
import 'parser/parser.dart';
import 'public_ast/api_dumper.dart';
import 'public_ast/public_ast_builder.dart';
import 'result.dart';
import 'transformer/transform.dart';
import 'utils.dart';

extension Swift2ObjCGeneratorMethod on Swift2ObjCGenerator {
  /// Used to generate the wrapper swift file and return metadata about the
  /// generated Objective-C wrapper declarations.
  Future<Swift2ObjCResult> generate({required Logger? logger}) =>
      _generateWrapper(
        this,
        Context(logger ?? (Logger.detached('dev/null')..level = Level.OFF)),
      );

  /// Parses the configured Swift inputs and dumps the public API AST in a
  /// concise, greppable format.
  Future<String> dumpApi({Logger? logger}) => _dumpApi(
    this,
    Context(logger ?? (Logger.detached('dev/null')..level = Level.OFF)),
  );
}

Future<String> _dumpApi(Swift2ObjCGenerator config, Context context) async {
  final (declarations, _) = await _parseInputs(config, context);
  final publicNodes = buildPublicAst(declarations);
  return ApiDumperVisitor.dump(publicNodes);
}

Future<Swift2ObjCResult> _generateWrapper(
  Swift2ObjCGenerator config,
  Context context,
) async {
  final (declarations, importedModuleNames) = await _parseInputs(
    config,
    context,
  );
  final publicNodes = buildPublicAst(declarations);
  for (final visitor in config.visitors) {
    visitor.visitAll(publicNodes);
  }

  final (transformedDeclarations, result) = transform(context, declarations);
  final wrapperCode = generate(
    transformedDeclarations,
    importedModuleNames: importedModuleNames,
    preamble: config.preamble,
  );

  File.fromUri(config.outputFile).writeAsStringSync(wrapperCode);
  return result;
}

Future<(List<Declaration>, List<String>)> _parseInputs(
  Swift2ObjCGenerator config,
  Context context,
) async {
  final Directory tempDir;
  final bool deleteTempDirWhenDone;

  var lazyTarget = config.target;
  Future<String> target() async => lazyTarget ??= await hostTargetTriple;
  var lazySdkPath = config.sdk;
  Future<Uri> sdkPath() async => lazySdkPath ??= await hostSdk;

  if (config.tempDir == null) {
    tempDir = Directory.systemTemp.createTempSync(defaultTempDirPrefix);
    deleteTempDirWhenDone = true;
  } else {
    tempDir = Directory.fromUri(config.tempDir!);
    deleteTempDirWhenDone = false;
  }
  tempDir.createSync();

  try {
    final sourceModules = <String?>[];
    final mergedSymbolgraph = ParsedSymbolgraph();

    final allInputConfigs = [...config.inputs, builtInInputConfig];

    for (final input in allInputConfigs) {
      if (input is HasSymbolgraphCommand) {
        await _generateSymbolgraphJson(
          (input as HasSymbolgraphCommand).symbolgraphCommand(
            await target(),
            path.absolute((await sdkPath()).path),
          ),
          tempDir,
        );
      }

      final symbolgraphFileName = switch (input) {
        FilesInputConfig() => '${input.tempModuleName}$symbolgraphFileSuffix',
        ModuleInputConfig() => '${input.module}$symbolgraphFileSuffix',
        JsonFileInputConfig() => path.absolute(input.jsonFile.path),
      };
      final symbolgraphJsonPath = path.join(tempDir.path, symbolgraphFileName);
      final symbolgraphJson = readJsonFile(symbolgraphJsonPath);

      sourceModules.add(switch (input) {
        FilesInputConfig() => null,
        ModuleInputConfig() => input.module,
        JsonFileInputConfig() => parseModuleName(symbolgraphJson),
      });
      mergedSymbolgraph.merge(parseSymbolgraph(input, symbolgraphJson));
    }

    final declarations = parseDeclarations(context, mergedSymbolgraph);
    return (declarations, sourceModules.nonNulls.toList());
  } finally {
    if (deleteTempDirWhenDone) {
      tempDir.deleteSync(recursive: true);
    }
  }
}

Future<void> _generateSymbolgraphJson(
  Command symbolgraphCommand,
  Directory workingDirectory,
) async {
  final result = await Process.run(
    symbolgraphCommand.executable,
    symbolgraphCommand.args,
    workingDirectory: workingDirectory.path,
  );

  if (result.exitCode != 0) {
    throw ProcessException(
      symbolgraphCommand.executable,
      symbolgraphCommand.args,
      'Error generating symbol graph \n${result.stdout} \n${result.stderr}',
    );
  }
}
