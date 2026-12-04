// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:async';

import 'package:hooks/hooks.dart';

import 'extension.dart';
import 'proguard_asset.dart';

/// Tests the main function of a `hook/build.dart` with [ProguardAsset]s.
///
/// Set [buildProguardAssets] to `false` to verify that the hook behaves as a
/// no-op when the embedder does not support [ProguardAsset]s.
///
/// Throws on hook input or output validation errors.
Future<void> testProguardBuildHook({
  required FutureOr<void> Function(List<String> arguments) mainMethod,
  required FutureOr<void> Function(BuildInput input, BuildOutput output) check,
  bool buildProguardAssets = true,
  bool? linkingEnabled,
  PackageUserDefines? userDefines,
  Map<String, List<EncodedAsset>>? assets,
}) => testBuildHook(
  mainMethod: mainMethod,
  check: check,
  linkingEnabled: linkingEnabled,
  userDefines: userDefines,
  assets: assets,
  extensions: [if (buildProguardAssets) ProguardAssetsExtension()],
);

/// Tests the main function of a `hook/link.dart` with [ProguardAsset]s.
///
/// Set [buildProguardAssets] to `false` to verify that the hook behaves as a
/// no-op when the embedder does not support [ProguardAsset]s.
///
/// Pass a `recorded_uses.json` path via [recordedUsesFile] to test hooks that
/// inspect `@RecordUse()` recordings.
///
/// Throws on hook input or output validation errors.
Future<void> testProguardLinkHook({
  required FutureOr<void> Function(List<String> arguments) mainMethod,
  required FutureOr<void> Function(LinkInput input, LinkOutput output) check,
  bool buildProguardAssets = true,
  Uri? recordedUsesFile,
  PackageUserDefines? userDefines,
  List<EncodedAsset>? assets,
  List<EncodedAsset>? assetsFromLinking,
}) => testLinkHook(
  mainMethod: mainMethod,
  check: check,
  recordedUsesFile: recordedUsesFile,
  userDefines: userDefines,
  assets: assets,
  assetsFromLinking: assetsFromLinking,
  extensions: [if (buildProguardAssets) ProguardAssetsExtension()],
);
