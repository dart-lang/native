// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';

import 'package:hooks/hooks.dart';

import 'proguard_asset.dart';
import 'syntax.g.dart';

Future<ValidationErrors> validateProguardAssetBuildInput(
  BuildInput input,
) async => _validateHookInput([
  for (final assets in input.assets.encodedAssets.values) ...assets,
]);

Future<ValidationErrors> validateProguardAssetLinkInput(
  LinkInput input,
) async => _validateHookInput(input.assets.encodedAssets);

ValidationErrors _validateHookInput(List<EncodedAsset> assets) {
  final errors = <String>[];
  for (final asset in assets) {
    if (!asset.isProguardAsset) continue;
    final syntaxErrors = _validateProguardAssetSyntax(asset);
    if (syntaxErrors.isNotEmpty) {
      errors.addAll(syntaxErrors);
      continue;
    }
    final proguardAsset = ProguardAsset.fromEncoded(asset);
    errors.addAll(
      _validateFile(
        'ProGuard asset "${proguardAsset.id}" file',
        proguardAsset.file,
      ),
    );
  }
  return errors;
}

Future<ValidationErrors> validateProguardAssetBuildOutput(
  BuildInput input,
  BuildOutput output,
) => _validateProguardAssetBuildOrLinkOutput(input, [
  ...output.assets.encodedAssets,
  ...output.assets.encodedAssetsForBuild,
  for (final assetList in output.assets.encodedAssetsForLinking.values)
    ...assetList,
], isBuild: true);

Future<ValidationErrors> validateProguardAssetLinkOutput(
  LinkInput input,
  LinkOutput output,
) => _validateProguardAssetBuildOrLinkOutput(
  input,
  output.assets.encodedAssets,
  isBuild: false,
);

Future<ValidationErrors> _validateProguardAssetBuildOrLinkOutput(
  HookInput input,
  List<EncodedAsset> encodedAssets, {
  required bool isBuild,
}) async {
  final errors = <String>[];
  final ids = <String>{};

  for (final asset in encodedAssets) {
    if (!asset.isProguardAsset) continue;
    final syntaxErrors = _validateProguardAssetSyntax(asset);
    if (syntaxErrors.isNotEmpty) {
      errors.addAll(syntaxErrors);
      continue;
    }
    _validateProguardAsset(
      input,
      ProguardAsset.fromEncoded(asset),
      errors,
      ids,
      isBuild: isBuild,
    );
  }
  return errors;
}

Future<ValidationErrors> validateProguardApplicationAssets(
  List<EncodedAsset> encodedAssets,
) async {
  final errors = <String>[];
  final ids = <String>{};
  for (final asset in encodedAssets) {
    if (!asset.isProguardAsset) continue;
    final syntaxErrors = _validateProguardAssetSyntax(asset);
    if (syntaxErrors.isNotEmpty) {
      errors.addAll(syntaxErrors);
      continue;
    }
    final proguardAsset = ProguardAsset.fromEncoded(asset);
    if (!ids.add(proguardAsset.id)) {
      errors.add(
        'More than one ProGuard asset with same "${proguardAsset.id}" id.',
      );
    }
  }
  return errors;
}

void _validateProguardAsset(
  HookInput input,
  ProguardAsset asset,
  ValidationErrors errors,
  Set<String> ids, {
  required bool isBuild,
}) {
  if (isBuild && asset.package != input.packageName) {
    errors.add(
      'ProGuard asset "${asset.id}" must have package name '
      '"${input.packageName}".',
    );
  }
  if (!ids.add(asset.id)) {
    errors.add('More than one ProGuard asset with same "${asset.id}" id.');
  }
  errors.addAll(_validateFile('ProGuard asset "${asset.id}" file', asset.file));
}

ValidationErrors _validateProguardAssetSyntax(EncodedAsset encodedAsset) {
  if (!encodedAsset.isProguardAsset) {
    return [];
  }
  final syntaxNode = ProguardAssetEncodingSyntax.fromJson(
    encodedAsset.encoding,
    path: encodedAsset.encodingJsonPath ?? [],
  );
  final syntaxErrors = syntaxNode.validate();
  if (syntaxErrors.isEmpty) {
    return [];
  }
  return [...syntaxErrors, _semanticValidationSkippedMessage(syntaxNode.path)];
}

String _semanticValidationSkippedMessage(List<Object> jsonPath) {
  final pathString = jsonPath.join('.');
  return "Syntax errors in '$pathString'. Semantic validation skipped.";
}

ValidationErrors _validateFile(
  String name,
  Uri uri, {
  bool mustExist = true,
  bool mustBeAbsolute = true,
}) {
  final errors = <String>[];
  if (mustBeAbsolute && !uri.isAbsolute) {
    errors.add(
      '$name (${uri.toFilePath()}) must be an absolute path. '
      'Prefer constructing it via `input.outputDirectoryShared` or '
      '`input.packageRoot`.',
    );
  }
  if (mustExist && !File.fromUri(uri).existsSync()) {
    errors.add('$name (${uri.toFilePath()}) does not exist as a file.');
  }
  return errors;
}
