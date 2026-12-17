// Copyright (c) 2024, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';

import 'package:native_assets_cli/code_assets.dart';

void main(List<String> arguments) async {
  await build(arguments, (input, output) async {
    final packageName = input.packageName;
    final targetOS = input.config.code.targetOS;
    final assetFile = input.outputDirectory.resolve(
      targetOS.dylibFileName(packageName),
    );
    await File.fromUri(assetFile).writeAsBytes([]);
    output.assets.code.add(
      CodeAsset(
        package: packageName,
        name: 'src/native_add_bindings.g.dart',
        linkMode: DynamicLoadingBundled(),
        os: targetOS,
        architecture: input.config.code.targetArchitecture,
        file: assetFile,
      ),
    );
  });
}
