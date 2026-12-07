// Copyright (c) 2023, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'package:file/file.dart';
import 'package:meta/meta.dart';
import 'package:package_config/package_config.dart';

import '../build_runner/build_runner.dart';

/// Directory layout for dealing with native assets.
///
/// For the [NativeAssetsBuildRunner] to correctly run hooks, multiple pieces of
/// information are required:
/// * [packageConfig] to know the list of all packages that may contain hooks.
/// * [packageConfigUri] to be able to get a dependency graph with `pub` and to
///   know where to cache/share asset builds.
///
/// The [NativeAssetsBuildRunner] builds assets in
/// `.dart_tool/hooks_runner/`. The directory layout follows pub's
/// convention for caching:
/// https://dart.dev/tools/pub/package-layout#project-specific-caching-for-tools
class PackageLayout {
  /// Package config containing the information of where to find the root [Uri]s
  /// of other packages.
  ///
  /// Can be `null` to enable quick construction of a
  /// [PackageLayout].
  final PackageConfig packageConfig;

  final Uri packageConfigUri;

  PackageLayout._(this.packageConfig, this.packageConfigUri);

  factory PackageLayout.fromPackageConfig(
    FileSystem fileSystem,
    PackageConfig packageConfig,
    Uri packageConfigUri,
  ) {
    assert(fileSystem.file(packageConfigUri).existsSync());
    packageConfigUri = packageConfigUri.normalizePath();
    return PackageLayout._(packageConfig, packageConfigUri);
  }

  static Future<PackageLayout> fromWorkingDirectory(
    FileSystem fileSystem,
    Uri workingDirectory,
  ) async {
    workingDirectory = workingDirectory.normalizePath();
    final packageConfigUri = await findPackageConfig(
      fileSystem,
      workingDirectory,
    );
    assert(await fileSystem.file(packageConfigUri).exists());
    final packageConfig = await loadPackageConfigUri(packageConfigUri!);
    return PackageLayout._(packageConfig, packageConfigUri);
  }

  /// Returns the [PackageLayout] for [workingDirectory], or `null` if no
  /// `.dart_tool/package_config.json` with a sibling `package_graph.json` is
  /// found in [workingDirectory] or any ancestor directory.
  @experimental
  static Future<PackageLayout?> tryFromWorkingDirectory(
    FileSystem fileSystem,
    Uri workingDirectory,
  ) async {
    workingDirectory = workingDirectory.normalizePath();
    final packageConfigUri = await findPackageConfig(
      fileSystem,
      workingDirectory,
    );
    if (packageConfigUri == null) {
      return null;
    }
    final packageGraphUri = packageConfigUri.resolve('package_graph.json');
    if (!await fileSystem.file(packageGraphUri).exists()) {
      return null;
    }
    final packageConfig = await loadPackageConfigUri(
      packageConfigUri,
      loader: (uri) async {
        final file = fileSystem.file(uri);
        if (!await file.exists()) return null;
        return await file.readAsBytes();
      },
    );
    return PackageLayout._(packageConfig, packageConfigUri);
  }

  static Future<Uri?> findPackageConfig(
    FileSystem fileSystem,
    Uri rootPackageRoot,
  ) async {
    final packageConfigUri = rootPackageRoot.resolve(
      '.dart_tool/package_config.json',
    );
    final file = fileSystem.file(packageConfigUri);
    if (await file.exists()) {
      return file.uri;
    }
    final parentUri = rootPackageRoot.resolve('../');
    if (parentUri == rootPackageRoot) {
      return null;
    }
    return findPackageConfig(fileSystem, parentUri);
  }

  /// The .dart_tool directory is used to store built artifacts and caches.
  ///
  /// This is the `.dart_tool/` directory where the package config is.
  ///
  /// When pub workspaces are used, the hook results are shared across all
  /// packages in the workspace.
  ///
  /// Each package should only modify the subfolder of `.dart_tool/` with its
  /// own name.
  /// https://dart.dev/tools/pub/package-layout#project-specific-caching-for-tools
  late final Uri dartTool = packageConfigUri.resolve('./');

  /// The directory where `package:hooks_runner` stores all persistent
  /// information.
  ///
  /// This folder is owned by `package:hooks_runnner`, no other package
  /// should read or modify it.
  /// https://dart.dev/tools/pub/package-layout#project-specific-caching-for-tools
  ///
  /// `$rootPackageRoot/.dart_tool/hooks_runner/`.
  late final Uri dartToolHooksRunner = dartTool.resolve('hooks_runner/');

  /// The root of `package:$packageName`.
  ///
  /// `$packageName/`.
  ///
  /// This folder is owned by pub, and should _never_ be written to.
  Uri packageRoot(String packageName) {
    final package = packageConfig[packageName];
    if (package == null) {
      throw StateError('Package $packageName not found in packageConfig.');
    }
    return package.root;
  }
}
