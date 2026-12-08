// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'package:code_assets/code_assets.dart';
import 'package:hooks/hooks.dart';

void main(List<String> args) => build(args, (input, output) async {
  if (!input.config.buildCodeAssets) {
    return;
  }

  // On POSIX platforms, we bind to malloc, calloc and free with @Native. When
  // building for Windows, we bind to CoTaskMemAlloc and CoTaskMemFree. These
  // are in ole32.dll, but the Dart VM loads that library unconditionally
  // (https://github.com/dart-lang/sdk/blob/002c909414c1b4e6433576c198b2c6b8a6308f0f/runtime/bin/native_assets_api_impl.cc#L169-L173).
  // So we can use LookupInProcess() unconditionally.
  output.assets.code.add(
    CodeAsset(
      package: 'ffi',
      name: 'src/allocation.dart',
      linkMode: LookupInProcess(),
    ),
  );
});
