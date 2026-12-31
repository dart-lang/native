// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

// dart format width=74

// ignore_for_file: avoid_print, unused_local_variable

import 'package:ffigen/ffigen.dart';
import 'package:package_config/package_config.dart';

void symbolFilesExample(PackageConfig? packageConfig) {
  // snippet-start#import_from_symbol_files
  final config = FfiGenerator(
    importType: importFromSymbolFiles([
      Uri.file('path/to/symbols1.yaml'),
      Uri.parse('package:other_pkg/symbols2.yaml'),
    ], packageConfig: packageConfig),
    output: Output(
      dart: DartOutput(path: Uri.file('lib/bindings.g.dart')),
    ),
    visitors: [Visitor(func: (node) => node.isIncluded = true)],
  );
  // snippet-end#import_from_symbol_files
}

void symbolFileExample() {
  // snippet-start#import_from_symbol_file
  final config = FfiGenerator(
    importType: importFromSymbolFile(Uri.file('path/to/symbols.yaml')),
    output: Output(
      dart: DartOutput(path: Uri.file('lib/bindings.g.dart')),
    ),
    visitors: [Visitor(func: (node) => node.isIncluded = true)],
  );
  // snippet-end#import_from_symbol_file
}

void importTypeExample() {
  // snippet-start#import_type
  const ffiImport = LibraryImport('ffi', 'dart:ffi');
  const customImport = LibraryImport(
    'custom',
    'package:my_pkg/types.dart',
  );

  final generator = FfiGenerator(
    output: Output(
      dart: DartOutput(path: Uri.file('lib/bindings.g.dart')),
    ),
    visitors: [Visitor(func: (node) => node.isIncluded = true)],
    importType: (declaration) {
      if (declaration.originalName == 'time_t') {
        return ImportedType(ffiImport, 'Int64', 'int', 'time_t');
      }
      if (declaration.originalName == 'MyCustomStruct') {
        return ImportedType(
          customImport,
          'MyCustomStruct',
          'MyCustomStruct',
          'MyCustomStruct',
          importedDartType: true,
        );
      }
      return null;
    },
  );
  // snippet-end#import_type
}
