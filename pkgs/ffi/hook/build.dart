// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'package:code_assets/code_assets.dart';
import 'package:hooks/hooks.dart';

void main(List<String> args) => build(args, (input, output) async {
  if (!input.config.buildCodeAssets || input.config.code.targetOS == .windows) {
    return;
  }

  // On POSIX platforms, we bind to malloc, calloc and free with @Native.
  output.assets.code.add(
    CodeAsset(
      package: 'ffi',
      name: 'src/allocation.dart',
      linkMode: LookupInProcess(),
    ),
  );
});
