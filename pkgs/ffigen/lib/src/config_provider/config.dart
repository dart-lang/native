// Copyright (c) 2024, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:ffi';

import 'package:logging/logging.dart';
import 'package:meta/meta.dart';

import '../ffigen.dart';
import 'config_types.dart';
import 'public_ast.dart';
import 'spec_utils.dart';

/// The generator that generates bindings for `dart:ffi` from C and Objective-C
/// headers.
///
/// At a minimum, you must specify the inputs, the outputs, and which APIs you
/// want to generate bindings for (using visitors).
///
/// ### Example
///
/// <!-- file://./../../../tool/snippets/generator_snippet.dart#main -->
/// ```dart
/// import 'package:ffigen/ffigen.dart';
///
/// Future<void> main() async {
///   final generator = FfiGenerator(
///     output: Output(
///       dart: DartOutput(path: Uri.file('lib/bindings.g.dart')),
///     ),
///     input: Input(entryPoints: [Uri.file('src/my_c_header.h')]),
///     visitors: [Visitor(func: (node) => node.isIncluded = true)],
///   );
///   await generator.generate();
/// }
/// ```
///
/// {@category Apple APIs}
/// {@category Objective-C Memory Management}
/// {@category Objective-C Method Filtering}
/// {@category Dealing with OS Differences}
/// {@category Objective-C Runtime Types}
/// {@category Objective-C Threading}
/// {@category Errors}
/// {@category FAQ}
final class FfiGenerator {
  /// The configuration for header parsing of [FfiGenerator].
  final Input input;

  /// C++ specific configuration.
  ///
  /// If `null`, C++ class bindings will not be generated.
  ///
  /// **EXPERIMENTAL**: C++ support is experimental. This part of the API
  /// may change or be removed in a future version without a deprecation notice.
  @experimental
  final Cpp? cpp;

  /// Objective-C specific configuration.
  ///
  /// If `null`, will only generate for C.
  final ObjectiveC? objectiveC;

  /// The configuration for outputting bindings.
  final Output output;

  /// AST visitors to run on the generated bindings to perform transformations
  /// before Dart code generation occurs.
  ///
  /// Visitors are executed sequentially in the order they appear in this list.
  /// Each visitor can inspect or mutate AST node names and properties (such as
  /// renaming functions, parameters, struct fields, enum constants, etc.).
  ///
  /// ### Examples
  ///
  /// Filtering declarations (note: top-level declarations have
  /// `isIncluded = false` by default):
  /// <!-- file://./../../../tool/snippets/visitor_snippet.dart#filter_closure -->
  /// ```dart
  /// Visitor(
  ///   func: (node) {
  ///     if (!node.originalName.startsWith('_')) {
  ///       node.isIncluded = true;
  ///     }
  ///   },
  /// )
  /// ```
  ///
  /// Renaming declarations:
  /// <!-- file://./../../../tool/snippets/visitor_snippet.dart#rename_closure -->
  /// ```dart
  /// Visitor(
  ///   struct: (node) {
  ///     if (node.originalName == 'custom_type') {
  ///       node.name = 'CustomType';
  ///     }
  ///   },
  /// )
  /// ```
  final List<Visitor> visitors;

  /// Returns an [ImportedType] if the given [Declaration] should be imported
  /// from another Dart library, or `null` otherwise.
  ///
  /// To import from YAML symbol files, call [importFromSymbolFile] or
  /// [importFromSymbolFiles], and pass the result here.
  ///
  /// It can also be used to manually map native types to Dart types:
  ///
  /// <!-- file://./../../../tool/snippets/symbol_files_snippet.dart#import_type -->
  /// ```dart
  /// const ffiImport = LibraryImport('ffi', 'dart:ffi');
  /// const customImport = LibraryImport(
  ///   'custom',
  ///   'package:my_pkg/types.dart',
  /// );
  ///
  /// final generator = FfiGenerator(
  ///   output: Output(
  ///     dart: DartOutput(path: Uri.file('lib/bindings.g.dart')),
  ///   ),
  ///   visitors: [Visitor(func: (node) => node.isIncluded = true)],
  ///   importType: (declaration) {
  ///     if (declaration.originalName == 'time_t') {
  ///       return ImportedType(ffiImport, 'Int64', 'int', 'time_t');
  ///     }
  ///     if (declaration.originalName == 'MyCustomStruct') {
  ///       return ImportedType(
  ///         customImport,
  ///         'MyCustomStruct',
  ///         'MyCustomStruct',
  ///         'MyCustomStruct',
  ///         importedDartType: true,
  ///       );
  ///     }
  ///     return null;
  ///   },
  /// );
  /// ```
  final ImportedType? Function(Declaration declaration) importType;

  static ImportedType? _defaultImportType(Declaration declaration) => null;

  /// Path to the clang library.
  ///
  /// Only visible for YamlConfig plumbing.
  @Deprecated('Only visible for YamlConfig plumbing.')
  final Uri? libclangDylib;

  const FfiGenerator({
    this.input = const Input(),
    this.cpp,
    this.objectiveC,
    required this.output,
    required this.visitors,
    this.importType = _defaultImportType,
    @Deprecated('Only visible for YamlConfig plumbing.') this.libclangDylib,
  }) : assert(
         cpp == null || objectiveC == null,
         'Cannot use C++ and Objective-C together.',
       );

  /// Run this generator.
  ///
  /// If provided, uses [logger] to output logs. Otherwise, uses a default
  /// logger that streams [Level.WARNING] to stdout and higher levels to stderr.
  Future<void> generate({Logger? logger, Uri? libclangDylib}) {
    return FfiGenGenerator(
      this,
    ).generate(logger: logger, libclangDylib: libclangDylib);
  }

  /// Parses the headers according to this config and dumps all user-visible
  /// AST nodes.
  ///
  /// Returns the formatted dump string.
  Future<String> dumpApi({Logger? logger, Uri? libclangDylib}) {
    return FfiGenGenerator(
      this,
    ).dumpApi(logger: logger, libclangDylib: libclangDylib);
  }
}

/// The configuration for header parsing of [FfiGenerator].
final class Input {
  /// Path to headers. May not contain globs.
  final List<Uri> entryPoints;

  /// Whether to include a specific header. This exists in addition to
  /// [entryPoints] to allow filtering of transitively included headers.
  final bool Function(Uri header) include;

  static bool _includeDefault(Uri header) => true;

  /// Command line arguments to pass to clang_compiler.
  ///
  /// By default, these options replace the default compiler options. To append
  /// them to the default options instead, set [appendCompilerOptions] to true.
  final List<String>? compilerOptions;

  /// Whether [compilerOptions] should be appended to the default compiler
  /// options, instead of replacing them.
  ///
  /// If this is true, [compilerOptions] must be set.
  final bool appendCompilerOptions;

  /// Whether to ignore compiler warnings/errors in source header files.
  ///
  /// Headers that can't be found are not ignored, except in Objective-C mode.
  final bool ignoreSourceErrors;

  const Input({
    this.entryPoints = const [],
    this.include = _includeDefault,
    this.compilerOptions,
    this.appendCompilerOptions = false,
    this.ignoreSourceErrors = false,
  });
}

/// Configuration for how to generate enums.
enum EnumStyle {
  /// Generate a real Dart enum.
  dartEnum,

  /// Generate the given enum as a series of int constants.
  ///
  /// Useful when enum values are also used as bit masks.
  intConstants,
}

/// Configuration for C++.
@experimental
final class Cpp {
  const Cpp();
}

/// Configuration for Objective-C.
final class ObjectiveC {
  // Undocumented option that changes code generation for package:objective_c.
  // The main difference is whether NSObject etc are imported from
  // package:objective_c (the default) or code genned like any other class.
  // This is necessary because package:objective_c can't import NSObject from
  // itself.
  @Deprecated('Only for internal use.')
  final bool generateForPackageObjectiveC;

  /// Minimum target versions for Objective-C APIs, per OS. APIs that were
  /// deprecated before this version will not be generated.
  final ExternalVersions externalVersions;

  /// Optional Clang target triple to pass via `-target` (for example,
  /// `arm64-apple-ios18.0`).
  final String? target;

  /// Optional Apple SDK directory to pass via `-isysroot` (for example,
  /// `macSdkUri` or `iosSdkUri`).
  ///
  /// Defaults to the host macOS SDK when `null`.
  final Uri? sdk;

  /// Whether to enable Clang modules (`-fmodules`).
  ///
  /// When `true`, passes `-fmodules` to Clang when parsing Objective-C headers
  /// and disables macro extraction as a workaround for an LLVM 23 hang on
  /// Apple frameworks.
  final bool enableModules;

  const ObjectiveC({
    this.externalVersions = const ExternalVersions(),
    this.target,
    this.sdk,
    this.enableModules = false,
    @Deprecated('Only for internal use.')
    this.generateForPackageObjectiveC = false,
  });
}

/// Configuration for outputting generated Dart bindings.
final class DartOutput {
  /// Path to write generated Dart bindings.
  final Uri path;

  const DartOutput({required this.path});
}

/// Configuration for outputting bindings.
final class Output {
  /// The output Dart configuration for the generated bindings.
  final DartOutput dart;

  /// The output Objective-C file for the generated Objective-C bindings.
  ///
  /// Defaults to the [dart] output path with a `.m` extension.
  ///
  /// This file is generated only when necessary for Objective-C interop. If
  /// generated, this file must be compiled by a build hook.
  final Uri? objectiveCFile;

  /// The output Cpp file for the generated Cpp class bindings.
  ///
  /// Defaults to the [dart] output path with a `.cpp` extension.
  ///
  /// This file is generated only when necessary for C++ interop. If generated,
  /// this file must be compiled by a build hook.
  final Uri? cppFile;

  /// The configuration for generating a symbol file.
  ///
  /// When specified, FFIgen will export a YAML symbol file containing symbol
  /// signatures and metadata, which allows other FFIgen configurations to
  /// import types from this library (via [FfiGenerator.importType]) instead
  /// of re-generating them.
  final SymbolFile? symbolFile;

  /// The type of comments to generate.
  final CommentType commentType;

  /// The preamble to add to the generated bindings.
  final String preamble;

  /// Whether to format the generated bindings.
  final bool format;

  /// The style of bindings to generate.
  final BindingStyle style;

  /// The output Dart file for the `@RecordUse()` name-to-symbol mapping.
  ///
  /// Experimental: The record uses feature needs to be enabled as experiment.
  @experimental
  final Uri? recordUseMapping;

  const Output({
    required this.dart,
    this.objectiveCFile,
    this.cppFile,
    this.symbolFile,
    this.commentType = const CommentType.def(),
    this.preamble = '',
    this.format = true,
    this.style = const NativeExternalBindings(),
    this.recordUseMapping,
  });
}

/// The style of `dart:ffi` bindings to generate.
///
/// Either static bindings ([NativeExternalBindings]) or dynamic bindings
/// ([DynamicLibraryBindings]).
sealed class BindingStyle {}

/// Generate bindings with [Native] external functions.
final class NativeExternalBindings implements BindingStyle {
  /// The asset id to use for the [Native] annotations.
  ///
  /// Must be a `package:<package_name>/<asset_name>` URI.
  ///
  /// If omitted, it will not be generated.
  final String? assetId;

  const NativeExternalBindings({this.assetId});
}

/// Generate bindings which take a [DynamicLibrary] or [DynamicLibrary.lookup]
/// parameter.
///
/// Generates a wrapper class which takes a [DynamicLibrary] or lookup
/// function in its constructor.
///
/// To generate static bindings use [NativeExternalBindings].
final class DynamicLibraryBindings implements BindingStyle {
  /// Name of the wrapper class.
  final String wrapperName;

  /// Doc comment for the wrapper class.
  final String? wrapperDocComment;

  const DynamicLibraryBindings({
    this.wrapperName = 'NativeLibrary',
    this.wrapperDocComment,
  });
}

/// Internal extensions on [Output] for resolving output paths.
@internal
extension OutputInternal on Output {
  Uri get objCFile => objectiveCFile ?? Uri.file('${dart.path.toFilePath()}.m');

  Uri get cppBindingsFile =>
      cppFile ?? Uri.file('${dart.path.toFilePath()}.cpp');
}
