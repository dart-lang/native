// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'package:hooks/hooks.dart';

import 'proguard_asset.dart';
import 'validation.dart';

/// The protocol extension for `hook/build.dart` and `hook/link.dart` with
/// [ProguardAsset]s.
final class ProguardAssetsExtension extends ProtocolExtension {
  ProguardAssetsExtension();

  @override
  void setupBuildInput(BuildInputBuilder input) {
    _setupConfig(input);
  }

  @override
  void setupLinkInput(LinkInputBuilder input) {
    _setupConfig(input);
  }

  void _setupConfig(HookInputBuilder input) {
    input.config.addBuildAssetTypes([ProguardAssetType.type]);
  }

  @override
  Future<ValidationErrors> validateBuildInput(BuildInput input) =>
      validateProguardAssetBuildInput(input);

  @override
  Future<ValidationErrors> validateLinkInput(LinkInput input) =>
      validateProguardAssetLinkInput(input);

  @override
  Future<ValidationErrors> validateBuildOutput(
    BuildInput input,
    BuildOutput output,
  ) => validateProguardAssetBuildOutput(input, output);

  @override
  Future<ValidationErrors> validateLinkOutput(
    LinkInput input,
    LinkOutput output,
  ) => validateProguardAssetLinkOutput(input, output);

  @override
  Future<ValidationErrors> validateApplicationAssets(
    List<EncodedAsset> assets,
  ) => validateProguardApplicationAssets(assets);

  @override
  Iterable<Uri> outputFiles(List<EncodedAsset> assets) sync* {
    for (final encodedAsset in assets) {
      if (encodedAsset.isProguardAsset) {
        yield encodedAsset.asProguardAsset.file;
      }
    }
  }
}
