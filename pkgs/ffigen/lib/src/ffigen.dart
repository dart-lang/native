// Copyright (c) 2024, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';

import 'package:cli_util/cli_logging.dart' show Ansi;
import 'package:logging/logging.dart';

import 'config_provider/api_dumper.dart';
import 'config_provider/config.dart';
import 'context.dart';
import 'header_parser.dart' show parse;
import 'logger.dart';

final _ansi = Ansi(Ansi.terminalSupportsAnsi);

extension FfiGenGenerator on FfiGenerator {
  /// Parses the headers according to this config and dumps all user-visible
  /// AST nodes.
  ///
  /// Returns the formatted dump string.
  Future<String> dumpApi({Logger? logger, Uri? libclangDylib}) async {
    logger ??= createDefaultLogger();
    final buffer = StringBuffer();
    final dumper = ApiDumperVisitor(buffer);

    final dumperConfig = FfiGenerator(
      input: input,
      cpp: cpp,
      objectiveC: objectiveC,
      output: output,
      visitors: [dumper],
      importType: importType,
      libclangDylib: libclangDylib,
    );
    final context = Context(logger, dumperConfig, libclangDylib: libclangDylib);
    parse(context);

    return buffer.toString();
  }

  /// Runs the entire generation pipeline for the given config.
  ///
  /// If provided, uses [logger] to output logs. Otherwise, uses a default
  /// logger that streams [Level.WARNING] to stdout and higher levels to stderr.
  Future<void> generate({Logger? logger, Uri? libclangDylib}) async {
    logger ??= createDefaultLogger();
    _checkAssetId();
    if (visitors.isEmpty) {
      logger.severe(
        'No visitors were provided. Top-level declarations are excluded by '
        'default, so no bindings will be generated. Provide at least one '
        'Visitor that sets `isIncluded = true` to include declarations.',
      );
    }
    final context = Context(logger, this, libclangDylib: libclangDylib);

    // Parse the bindings according to config object provided.
    final library = parse(context);

    // Generate files for the parsed bindings.
    final gen = File(output.dart.path.toFilePath());
    await library.generateFile(gen, format: output.format);
    logger.info(
      _successPen('Finished, Bindings generated in ${gen.absolute.path}'),
    );

    final objCGen = File(output.objCFile.toFilePath());
    if (library.generateObjCFile(objCGen)) {
      logger.info(
        _successPen(
          'Finished, Objective C bindings generated '
          'in ${objCGen.absolute.path}',
        ),
      );
    }

    final cppGen = File(output.cppBindingsFile.toFilePath());
    if (library.generateCppFile(cppGen)) {
      logger.info(
        _successPen(
          'Finished, Cpp bindings generated in ${cppGen.absolute.path}',
        ),
      );
    }

    final recordUseMappingFile = output.recordUseMapping;
    if (recordUseMappingFile != null) {
      final recordUseMappingGen = File(recordUseMappingFile.toFilePath());
      if (await library.generateRecordUseMappingFile(
        recordUseMappingGen,
        format: output.format,
      )) {
        logger.info(
          _successPen(
            'Finished, RecordUse Mapping generated '
            'in ${recordUseMappingGen.absolute.path}',
          ),
        );
      }
    }

    final symbolFile = output.symbolFile;
    if (symbolFile != null) {
      final symbolFileGen = File(symbolFile.output.toFilePath());
      library.generateSymbolOutputFile(
        symbolFileGen,
        symbolFile.importPath.toString(),
      );
      logger.info(
        _successPen(
          'Finished, Symbol Output generated in '
          '${symbolFileGen.absolute.path}',
        ),
      );
    }
  }

  void _checkAssetId() {
    final style = output.style;
    if (style is! NativeExternalBindings) return;
    final assetId = style.assetId;
    if (assetId == null) return;
    final uri = Uri.tryParse(assetId);
    if (uri == null ||
        uri.toString() != assetId ||
        !uri.isScheme('package') ||
        uri.hasAuthority ||
        uri.hasAbsolutePath ||
        uri.pathSegments.length < 2 ||
        !RegExp(r'^[a-zA-Z_][a-zA-Z0-9_]*$').hasMatch(uri.pathSegments.first) ||
        uri.pathSegments.contains('')) {
      throw ArgumentError.value(
        assetId,
        'NativeExternalBindings.assetId',
        'Must be a `package:<package_name>/<asset_name>` URI. Note that '
            '`CBuilder.library` prepends `package:<package_name>/` to its '
            '`assetName`',
      );
    }
  }

  static String _successPen(String str) => '${_ansi.green}$str${_ansi.none}';
}
