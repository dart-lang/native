// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'package:hooks/hooks.dart';

import 'proguard_asset.dart';

/// Extension to [HookConfig] providing access to configuration specific to
/// ProGuard assets.
extension HookConfigProguardConfig on HookConfig {
  /// Whether the embedder supports bundling [ProguardAsset]s.
  bool get buildProguardAssets =>
      buildAssetTypes.contains(ProguardAssetType.type);
}

/// Link input extension for [ProguardAsset]s.
extension LinkInputProguardAssets on LinkInputAssets {
  /// Returns the [ProguardAsset]s that were sent to this linker.
  ///
  /// NOTE: If the linker implementation depends on the contents of the files of
  /// these assets (e.g. by merging or transforming them), the linker script
  /// must add those files as dependencies via
  /// [HookOutputDependenciesBuilder.add] to ensure the linker is re-run when
  /// the file contents change.
  Iterable<ProguardAsset> get proguard => encodedAssets
      .where((e) => e.isProguardAsset)
      .map(ProguardAsset.fromEncoded);
}

/// Extension on [BuildOutputAssetsBuilder] to add [ProguardAsset]s.
extension BuildOutputAssetsBuilderProguard on BuildOutputAssetsBuilder {
  /// Provides access to emitting [ProguardAsset]s.
  ///
  /// Should only be used if
  /// [HookConfigProguardConfig.buildProguardAssets] is `true`.
  BuildOutputProguardAssetsBuilder get proguard =>
      BuildOutputProguardAssetsBuilder._(this);
}

/// Builder for adding [ProguardAsset]s to a [BuildOutputBuilder].
final class BuildOutputProguardAssetsBuilder {
  BuildOutputProguardAssetsBuilder._(this._output);

  final BuildOutputAssetsBuilder _output;

  /// Adds the given [asset] to the hook output with [routing].
  ///
  /// The [ProguardAsset.file] must be an absolute path. Prefer constructing the
  /// path via [HookInput.outputDirectoryShared] or [HookInput.outputDirectory]
  /// for files emitted during a hook, and via [HookInput.packageRoot] for files
  /// which are part of the package.
  void add(ProguardAsset asset, {AssetRouting routing = const ToAppBundle()}) =>
      _output.addEncodedAsset(asset.encode(), routing: routing);

  /// Adds the given [assets] to the hook output with [routing].
  void addAll(
    Iterable<ProguardAsset> assets, {
    AssetRouting routing = const ToAppBundle(),
  }) {
    for (final asset in assets) {
      add(asset, routing: routing);
    }
  }
}

/// Extension on [LinkOutputAssetsBuilder] to add [ProguardAsset]s.
extension LinkOutputAssetsBuilderProguard on LinkOutputAssetsBuilder {
  /// Provides access to emitting [ProguardAsset]s.
  ///
  /// Should only be used if
  /// [HookConfigProguardConfig.buildProguardAssets] is `true`.
  LinkOutputProguardAssetsBuilder get proguard =>
      LinkOutputProguardAssetsBuilder._(this);
}

/// Builder for adding [ProguardAsset]s to a [LinkOutputBuilder].
final class LinkOutputProguardAssetsBuilder {
  LinkOutputProguardAssetsBuilder._(this._output);

  final LinkOutputAssetsBuilder _output;

  /// Adds the given [asset] to the link hook output with [routing].
  void add(
    ProguardAsset asset, {
    LinkAssetRouting routing = const ToAppBundle(),
  }) => _output.addEncodedAsset(asset.encode(), routing: routing);

  /// Adds the given [assets] to the link hook output with [routing].
  void addAll(
    Iterable<ProguardAsset> assets, {
    LinkAssetRouting routing = const ToAppBundle(),
  }) {
    for (final asset in assets) {
      add(asset, routing: routing);
    }
  }
}

/// Provides access to [ProguardAsset]s from a build hook output.
extension BuildOutputProguardAssets on BuildOutputAssets {
  /// The [ProguardAsset]s in this build hook output.
  List<ProguardAsset> get proguard => encodedAssets
      .where((asset) => asset.isProguardAsset)
      .map<ProguardAsset>(ProguardAsset.fromEncoded)
      .toList();
}

/// Provides access to [ProguardAsset]s from a link hook output.
extension LinkOutputProguardAssets on LinkOutputAssets {
  /// The [ProguardAsset]s in this link hook output.
  List<ProguardAsset> get proguard => encodedAssets
      .where((asset) => asset.isProguardAsset)
      .map<ProguardAsset>(ProguardAsset.fromEncoded)
      .toList();
}
