// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'package:hooks/hooks.dart';
import 'package:meta/meta.dart';

import 'syntax.g.dart';

/// A ProGuard/R8 rules file emitted by a Dart build or link hook for Android
/// builds.
///
/// The [file] must be an absolute file URI pointing to a `.pro` file.
@immutable
final class ProguardAsset {
  /// Creates a [ProguardAsset].
  const ProguardAsset({
    required this.file,
    required this.name,
    required this.package,
  });

  /// Constructs a [ProguardAsset] from an [EncodedAsset].
  factory ProguardAsset.fromEncoded(EncodedAsset asset) {
    assert(asset.isProguardAsset);
    final syntaxNode = ProguardAssetEncodingSyntax.fromJson(
      asset.encoding,
      path: asset.encodingJsonPath ?? [],
    );
    return ProguardAsset(
      file: syntaxNode.file,
      name: syntaxNode.name,
      package: syntaxNode.package,
    );
  }

  /// The absolute file URI containing ProGuard/R8 rules.
  ///
  /// Prefer constructing the path via [HookInput.outputDirectoryShared] or
  /// [HookInput.outputDirectory] for files emitted during a hook, and via
  /// [HookInput.packageRoot] for files which are part of the package.
  final Uri file;

  /// The name of this asset, unique within [package].
  final String name;

  /// The package which contains this asset.
  final String package;

  /// The identifier for this ProGuard asset (`package:<package>/<name>`).
  String get id => 'package:$package/$name';

  @override
  bool operator ==(Object other) {
    if (other is! ProguardAsset) {
      return false;
    }
    return other.package == package &&
        other.name == name &&
        other.file.toFilePath() == file.toFilePath();
  }

  @override
  int get hashCode => Object.hash(package, name, file.toFilePath());

  /// Encodes this asset into an [EncodedAsset] for hook JSON serialization.
  EncodedAsset encode() {
    final encoding = ProguardAssetEncodingSyntax(
      file: file,
      name: name,
      package: package,
    );
    return EncodedAsset(ProguardAssetType.type, encoding.json);
  }

  @override
  String toString() => 'ProguardAsset(${encode().encoding})';
}

/// Asset type identifier for [ProguardAsset].
extension ProguardAssetType on ProguardAsset {
  /// The hook protocol asset type string.
  static const String type = ProguardAssetSyntax.typeValue;
}

/// Methods on [EncodedAsset] for [ProguardAsset]s.
extension EncodedProguardAsset on EncodedAsset {
  /// Whether this encoded asset is a [ProguardAsset].
  bool get isProguardAsset => type == ProguardAssetType.type;

  /// Decodes this asset as a [ProguardAsset].
  ProguardAsset get asProguardAsset => ProguardAsset.fromEncoded(this);
}
