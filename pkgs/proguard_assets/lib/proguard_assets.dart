// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

/// @docImport 'src/proguard_assets/config.dart';
/// @docImport 'src/proguard_assets/proguard_asset.dart';
/// @docImport 'src/proguard_assets/testing.dart';
///
/// ProGuard/R8 asset support for hook authors.
///
/// A [ProguardAsset] bundles a `.pro` file with ProGuard/R8 keep rules for
/// Android Dart and Flutter applications.
///
/// For more documentation of hooks, refer to the API docs of
/// [`package:hooks`](https://pub.dev/packages/hooks).
library;

export 'src/proguard_assets/config.dart'
    show
        BuildOutputAssetsBuilderProguard,
        BuildOutputProguardAssets,
        BuildOutputProguardAssetsBuilder,
        HookConfigProguardConfig,
        LinkInputProguardAssets,
        LinkOutputAssetsBuilderProguard,
        LinkOutputProguardAssets,
        LinkOutputProguardAssetsBuilder;
export 'src/proguard_assets/extension.dart';
export 'src/proguard_assets/proguard_asset.dart'
    show EncodedProguardAsset, ProguardAsset, ProguardAssetType;
export 'src/proguard_assets/testing.dart'
    show testProguardBuildHook, testProguardLinkHook;
