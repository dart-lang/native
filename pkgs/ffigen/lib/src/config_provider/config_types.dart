// Copyright (c) 2020, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

/// Contains all the neccesary classes required by config.
library;

import 'dart:io';

import 'package:logging/logging.dart';
import 'package:pub_semver/pub_semver.dart';
import 'package:quiver/pattern.dart' as quiver;

import '../code_generator.dart';
import 'config.dart';
import 'path_finder.dart';
import 'utils.dart';

export 'package:pub_semver/pub_semver.dart' show Version;

enum Language { c, objc }

/// Configuration for generated comments.
class CommentType {
  /// The style of comments to parse.
  final CommentStyle style;

  /// The length of comments to generate.
  final CommentLength length;

  const CommentType(this.style, this.length);

  /// Sets default style as [CommentStyle.doxygen], default length as
  /// [CommentLength.full].
  const CommentType.def()
    : style = CommentStyle.doxygen,
      length = CommentLength.full;

  /// Disables any comments.
  const CommentType.none()
    : style = CommentStyle.doxygen,
      length = CommentLength.none;
}

/// The style of comments to parse from headers.
enum CommentStyle {
  /// Parse Doxygen-style comments.
  doxygen,

  /// Match any comments.
  any,
}

/// The length of comments to generate.
enum CommentLength {
  /// Do not generate comments.
  none,

  /// Generate brief comments.
  brief,

  /// Generate full comments.
  full,
}

/// How dependent structs or unions are generated.
enum CompoundDependencies {
  /// Generate the full definition.
  full,

  /// Generate as an opaque struct or union.
  opaque,
}

/// Controls whether and how a `Typealias` (typedef) is included in generated
/// code.
enum TypealiasInclude {
  /// Never generate a typedef declaration for this typealias.
  ///
  /// Any generated functions, structs, or other bindings that reference this
  /// typealias will inline the underlying aliased type instead.
  never,

  /// Generate a typedef declaration only if this typealias is referenced by
  /// another generated binding.
  ///
  /// If no generated bindings reference this typealias, it is omitted.
  ifUsed,

  /// Always generate a typedef declaration for this typealias, even if no
  /// other generated bindings reference it.
  always,
}

/// Holds config for how Structs Packing will be overriden.
class StructPackingOverride {
  final List<(RegExp, int?)> _matchers;

  StructPackingOverride(this._matchers);

  /// Returns pack value for [name].
  PackingValue? getOverridenPackValue(String name) {
    for (final (regex, value) in _matchers) {
      if (quiver.matchesFull(regex, name)) {
        return PackingValue(value);
      }
    }
    return null;
  }
}

// Holds headers and filters for header.
class YamlHeaders {
  /// Path to headers.
  ///
  /// This contains all the headers, after extraction from Globs.
  final List<Uri> entryPoints;

  /// Include filter for headers.
  final HeaderIncludeFilter includeFilter;

  YamlHeaders({List<String>? entryPoints, HeaderIncludeFilter? includeFilter})
    : entryPoints = entryPoints?.map(Uri.file).toList() ?? [],
      includeFilter = includeFilter ?? GlobHeaderFilter();
}

abstract class HeaderIncludeFilter {
  bool shouldInclude(Uri headerSourceFile);
}

class GlobHeaderFilter extends HeaderIncludeFilter {
  List<quiver.Glob>? includeGlobs = [];

  GlobHeaderFilter({this.includeGlobs});

  @override
  bool shouldInclude(Uri headerSourceFile) {
    // Return true if header was included.
    for (final globPattern in includeGlobs!) {
      if (quiver.matchesFull(globPattern, headerSourceFile.toFilePath())) {
        return true;
      }
    }

    // If any includedInclusionHeaders is provided, return false.
    if (includeGlobs!.isNotEmpty) {
      return false;
    } else {
      return true;
    }
  }
}

/// A generic declaration config, used for Functions, Structs, Enums, Macros,
/// unnamed Enums and Globals.
final class YamlDeclarationFilters {
  final YamlIncluder _includer;
  final YamlRenamer _renamer;
  final YamlMemberRenamer _memberRenamer;
  final YamlIncluder _symbolAddressIncluder;
  final YamlMemberIncluder _memberIncluder;
  final bool excludeAllByDefault;

  YamlDeclarationFilters({
    YamlIncluder? includer,
    YamlRenamer? renamer,
    YamlMemberRenamer? memberRenamer,
    YamlIncluder? symbolAddressIncluder,
    YamlMemberIncluder? memberIncluder,
    required this.excludeAllByDefault,
  }) : _includer = includer ?? YamlIncluder(),
       _renamer = renamer ?? YamlRenamer(),
       _memberRenamer = memberRenamer ?? YamlMemberRenamer(),
       _symbolAddressIncluder =
           symbolAddressIncluder ?? YamlIncluder.excludeByDefault(),
       _memberIncluder = memberIncluder ?? YamlMemberIncluder();

  /// Applies renaming and returns the result.
  String? rename(Declaration declaration) =>
      _renamer.rename(declaration.originalName);

  /// Applies member renaming and returns the result.
  String? renameMember(Declaration declaration, String member) =>
      _memberRenamer.rename(declaration.originalName, member);

  /// Checks if a name is allowed by a filter.
  bool shouldInclude(Declaration declaration) =>
      _includer.shouldInclude(declaration.originalName, excludeAllByDefault);

  /// Checks if the symbol address should be included for this name.
  bool shouldIncludeSymbolAddress(Declaration declaration) =>
      _symbolAddressIncluder.shouldInclude(declaration.originalName);

  /// Checks if a member is allowed by a filter.
  bool shouldIncludeMember(Declaration declaration, String member) =>
      _memberIncluder.shouldInclude(declaration.originalName, member);
}

/// Matches `$<single_digit_int>`, value can be accessed in group 1 of match.
final replaceGroupRegexp = RegExp(r'\$([0-9])');

/// Match/rename using [regExp].
class RegExpRenamer {
  final RegExp regExp;
  final String replacementPattern;

  RegExpRenamer(this.regExp, this.replacementPattern);

  /// Returns true if [str] has a full match with [regExp].
  bool matches(String str) => quiver.matchesFull(regExp, str);

  /// Renames [str] according to [replacementPattern].
  ///
  /// Returns `null` if [regExp] doesn't have a full match.
  String? rename(String str) {
    if (matches(str)) {
      // Get match.
      final regExpMatch = regExp.firstMatch(str)!;

      /// Get group values.
      /// E.g for `str`: `clang_dispose` and `regExp`: `clang_(.*)`
      /// groups will be `0`: `clang_disponse`, `1`: `dispose`.
      final groups = regExpMatch.groups(
        List.generate(regExpMatch.groupCount, (index) => index) +
            [regExpMatch.groupCount],
      );

      /// Replace all `$<int>` symbols with respective groups (if any).
      final result = replacementPattern.replaceAllMapped(replaceGroupRegexp, (
        match,
      ) {
        final groupInt = int.parse(match.group(1)!);
        return groups[groupInt]!;
      });
      return result;
    } else {
      return null;
    }
  }

  @override
  String toString() {
    return 'Regexp: $regExp, ReplacementPattern: $replacementPattern';
  }
}

/// Filter pack used for both the includer and excluder of [YamlIncluder].
class YamlFilter {
  final List<RegExp> _matchers;
  final Set<String> _full;

  YamlFilter({List<RegExp>? matchers, Set<String>? full})
    : _full = full ?? {},
      _matchers = matchers ?? [];

  bool get isEmpty => _full.isEmpty && _matchers.isEmpty;

  bool matches(String name) =>
      _full.contains(name) ||
      _matchers.any((re) => quiver.matchesFull(re, name));
}

/// Handles `include/exclude` logic for a declaration.
class YamlIncluder {
  final YamlFilter _include;
  final YamlFilter _exclude;

  YamlIncluder({
    List<RegExp>? includeMatchers,
    Set<String>? includeFull,
    List<RegExp>? excludeMatchers,
    Set<String>? excludeFull,
  }) : _include = YamlFilter(matchers: includeMatchers, full: includeFull),
       _exclude = YamlFilter(matchers: excludeMatchers, full: excludeFull);

  YamlIncluder.excludeByDefault()
    : _include = YamlFilter(),
      _exclude = YamlFilter(matchers: [RegExp('.*', dotAll: true)]);

  /// Returns true if [name] is allowed.
  ///
  /// Exclude overrides include.
  bool shouldInclude(String name, [bool excludeAllByDefault = false]) {
    if (_exclude.matches(name)) return false;
    if (_include.matches(name)) return true;

    // If user has provided 'include' field in the filter, then default
    // matching is false.
    if (!_include.isEmpty) return false;

    // Otherwise, fall back to the default behavior for empty filters.
    return !excludeAllByDefault;
  }
}

/// Handles `full/regexp` renaming logic.
class YamlRenamer {
  final Map<String, String> _renameFull;
  final List<RegExpRenamer> _renameMatchers;

  YamlRenamer({
    List<RegExpRenamer>? renamePatterns,
    Map<String, String>? renameFull,
  }) : _renameMatchers = renamePatterns ?? [],
       _renameFull = renameFull ?? {};

  YamlRenamer.noRename() : _renameMatchers = [], _renameFull = {};

  String? rename(String name) {
    // Apply full rename (if any).
    if (_renameFull.containsKey(name)) {
      return _renameFull[name]!;
    }

    // Apply rename regexp (if matches).
    for (final renamer in _renameMatchers) {
      if (renamer.rename(name) case final rename?) {
        return rename;
      }
    }

    // No renaming is provided for this declaration, return null.
    return null;
  }
}

/// Match declaration name using [declarationRegExp].
class RegExpMemberRenamer {
  final RegExp declarationRegExp;
  final YamlRenamer memberRenamer;

  RegExpMemberRenamer(this.declarationRegExp, this.memberRenamer);

  /// Returns true if [declaration] has a full match with [declarationRegExp].
  bool matchesDeclarationName(String declaration) =>
      quiver.matchesFull(declarationRegExp, declaration);

  @override
  String toString() {
    return 'DeclarationRegExp: $declarationRegExp, '
        'YamlMemberRenamer: $memberRenamer';
  }
}

/// Handles `full/regexp` member renaming.
class YamlMemberRenamer {
  final Map<String, YamlRenamer> _memberRenameFull;
  final List<RegExpMemberRenamer> _memberRenameMatchers;

  final Map<String, YamlRenamer> _cache = {};

  YamlMemberRenamer({
    Map<String, YamlRenamer>? memberRenameFull,
    List<RegExpMemberRenamer>? memberRenamePattern,
  }) : _memberRenameFull = memberRenameFull ?? {},
       _memberRenameMatchers = memberRenamePattern ?? [];

  String? rename(String declaration, String member) {
    if (_cache.containsKey(declaration)) {
      return _cache[declaration]!.rename(member);
    }

    // Apply full rename (if any).
    if (_memberRenameFull.containsKey(declaration)) {
      // Add to cache.
      _cache[declaration] = _memberRenameFull[declaration]!;
      return _cache[declaration]!.rename(member);
    }

    // Apply rename regexp (if matches).
    for (final renamer in _memberRenameMatchers) {
      if (renamer.matchesDeclarationName(declaration)) {
        // Add to cache.
        _cache[declaration] = renamer.memberRenamer;
        return _cache[declaration]!.rename(member);
      }
    }

    // No renaming is provided for this declaration, return null.
    return null;
  }
}

class YamlMemberIncluder {
  final Map<String, YamlIncluder> _memberIncluderFull;
  final List<(RegExp, YamlIncluder)> _memberIncluderMatchers;

  YamlMemberIncluder({
    Map<String, YamlIncluder>? memberIncluderFull,
    List<(RegExp, YamlIncluder)>? memberIncluderMatchers,
  }) : _memberIncluderFull = memberIncluderFull ?? {},
       _memberIncluderMatchers = memberIncluderMatchers ?? [];

  bool shouldInclude(String declaration, String member) {
    // Full matches take priority.
    final fullMatch = _memberIncluderFull[declaration];
    if (fullMatch != null) return fullMatch.shouldInclude(member);

    // Check regex matchers.
    for (final (re, includer) in _memberIncluderMatchers) {
      if (quiver.matchesFull(re, declaration)) {
        return includer.shouldInclude(member);
      }
    }

    // By default, include all members.
    return true;
  }
}

bool hasSysrootOpt(List<String>? opts) =>
    opts != null &&
    opts.any(
      (opt) =>
          opt.startsWith('-isysroot') ||
          opt == '--sysroot' ||
          opt.startsWith('--sysroot='),
    );

List<String> defaultCompilerOpts(
  Logger logger, {
  bool macIncludeStdLib = true,
  bool includeMacSysroot = true,
  bool cpp = false,
  String? libclangDylibPath,
}) {
  final resourceDir = libclangDylibPath != null
      ? findClangResourceDir(logger, libclangDylibPath)
      : null;
  return [
    if (resourceDir != null) ...['-resource-dir', resourceDir],
    if (cpp) ...[
      '-x',
      'c++',
      '-std=c++17',
      if (Platform.isMacOS && includeMacSysroot) ...['-isysroot', macSdkPath],
    ] else ...[
      if (Platform.isMacOS && macIncludeStdLib)
        ...getCStandardLibraryHeadersForMac(logger),
      if (Platform.isMacOS) '-Wno-nullability-completeness',
    ],
  ];
}

/// Computes compiler options based on [config] and [logger].
List<String> computeCompilerOpts({
  required FfiGenerator config,
  required Logger logger,
  String? libclangDylibPath,
}) {
  final userOpts = config.input.compilerOptions;
  final hasSysroot = hasSysrootOpt(userOpts);
  return [
    if (config.input.appendCompilerOptions || userOpts == null)
      ...defaultCompilerOpts(
        logger,
        macIncludeStdLib: !hasSysroot,
        includeMacSysroot: !hasSysroot,
        cpp: config.cpp != null,
        libclangDylibPath: libclangDylibPath,
      ),
    ...?userOpts,
  ];
}

/// Handles config for automatically added compiler options.
class CompilerOptsAuto {
  final bool macIncludeStdLib;

  CompilerOptsAuto({bool? macIncludeStdLib})
    : macIncludeStdLib = macIncludeStdLib ?? true;

  /// Extracts compiler options based on OS and config.
  List<String> extractCompilerOpts(Logger logger, {String? libclangDylibPath}) {
    return defaultCompilerOpts(
      logger,
      macIncludeStdLib: macIncludeStdLib,
      libclangDylibPath: libclangDylibPath,
    );
  }
}

class _ObjCModuleEntry {
  final RegExp pattern;
  final String moduleName;

  _ObjCModuleEntry(this.pattern, this.moduleName);
}

/// Handles applying module prefixes to ObjC classes.
class ObjCModules {
  final _prefixes = <_ObjCModuleEntry>[];

  ObjCModules(Map<String, String> prefixes) {
    for (final entry in prefixes.entries) {
      _prefixes.add(_ObjCModuleEntry(RegExp(entry.key), entry.value));
    }
  }

  /// If any of the prefixing patterns match, returns the corresponding module.
  /// Otherwise returns null.
  String? getModule(String className) {
    for (final entry in _prefixes) {
      if (quiver.matchesFull(entry.pattern, className)) {
        return entry.moduleName;
      }
    }
    return null;
  }
}

class FfiNativeConfig {
  final bool enabled;
  final String? assetId;

  const FfiNativeConfig({required this.enabled, this.assetId});
}

/// Configuration for generating a symbol file.
///
/// Symbol files allow other FFIgen runs to import and reuse symbols defined in
/// these bindings rather than regenerating them.
class SymbolFile {
  /// The package or file URI that other bindings will use to import the
  /// generated Dart bindings for these symbols.
  ///
  /// Using a `package:...` URI is recommended for cross-package imports, so
  /// that other packages can resolve the import regardless of directory
  /// structure.
  final Uri importPath;

  /// The file URI where YAML symbol file will be generated.
  final Uri output;

  SymbolFile(this.importPath, this.output);
}

class OutputConfig {
  final String output;
  final String? outputObjC;
  final SymbolFile? symbolFile;

  OutputConfig(this.output, this.outputObjC, this.symbolFile);
}

/// A specialization of a variadic function with specific argument types.
class VarArgFunction {
  /// A suffix to append to the function name for this variant.
  String postfix;

  /// The types that will be passed as the variadic parameters, replacing the
  /// `...` in the original definition.
  ///
  /// Supported type strings are:
  /// - Primitive C types such as `int`, `uint64_t`, `size_t`, or `double`.
  /// - A type defined elsewhere in the same generated bindings.
  /// - An import from a built in package like `package:ffi`.
  /// - Any name that [FfiGenerator]`.importType` converts to an [ImportedType].
  /// - Any above type, followed by any number of `*` to represent pointers.
  ///
  /// Note: We're using `String`s to represent these types, for consistency with
  /// the legacy YAML format. This approach has worked for our YAML users for
  /// years, but it's not ideal for a Dart API. We may switch to representing
  /// types as Dart objects in future, but if we do, the design will be based on
  /// user feedback. If you have a use case for a Dart representation of these
  /// types, let us know by filing an issue on GitHub.
  List<String> types;

  VarArgFunction({this.postfix = '', required this.types});
}

/// Struct byte alignment packing value override.
class PackingValue {
  /// The byte alignment packing value.
  int? value;
  PackingValue(this.value);
}

/// A declaration, such as a function or a class.
class Declaration {
  /// A unique identifier for the declaration.
  ///
  /// USR stands for Unified Symbol Resolution. It is an ID generated by clang
  /// that is designed to be unique, and stable across compilations, but not
  /// human readable.
  ///
  /// It's usually easiest to filter the declaration by the [originalName]. But
  /// the name alone might not be unique. If you have two different declarations
  /// with the same [originalName], log their [usr]s, and use that to make your
  /// filtering more specific.
  final String usr;

  /// The original name of the declaration in source code, before any renaming.
  final String originalName;

  Declaration({required this.usr, required this.originalName});
}

/// Target OS version constraints for external platform APIs (such as
/// Objective-C APIs).
///
/// Interfaces, methods, and other API elements in headers may include
/// platform availability annotations indicating when they were introduced,
/// deprecated, or obsoleted. If an API element is present in all target
/// versions, it is generated normally. If it's present in some target versions,
/// a runtime version check is generated. If it's not present in any target
/// versions, the API element is not generated at all.
///
/// If all fields are `null`, no version based filtering is applied. If some
/// fields are non-`null`, filtering is based on the non-`null` fields.
class ExternalVersions {
  /// Target version range for iOS.
  ///
  /// If `null`, no version-based filtering is applied for iOS.
  final Versions? ios;

  /// Target version range for macOS.
  ///
  /// If `null`, no version-based filtering is applied for macOS.
  final Versions? macos;

  const ExternalVersions({this.ios, this.macos});
}

/// Represents a version range constraint with an optional minimum and maximum
/// version.
///
/// If [min] and [max] are both `null`, all versions are accepted.
class Versions {
  /// The minimum target OS version.
  ///
  /// If `null`, there is no minimum version floor.
  final Version? min;

  /// The maximum target OS version.
  ///
  /// If `null`, there is no maximum version ceiling.
  final Version? max;

  const Versions({this.min, this.max});
}
