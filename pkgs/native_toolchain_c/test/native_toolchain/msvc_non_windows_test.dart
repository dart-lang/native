// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

@TestOn('!windows')
library;

import 'dart:io';

import 'package:logging/logging.dart';
import 'package:native_toolchain_c/src/native_toolchain/clang.dart';
import 'package:native_toolchain_c/src/native_toolchain/msvc.dart';
import 'package:native_toolchain_c/src/tool/tool_resolver.dart';
import 'package:test/test.dart';

import '../helpers.dart';

void main() {
  if (Platform.isWindows) {
    // Avoid needing status files on Dart SDK CI.
    return;
  }

  for (final tool in [visualStudioX64, visualStudioArm64]) {
    test('${tool.name} resolves to nothing without warning', () async {
      final logs = <LogRecord>[];
      final instances = await tool.defaultResolver!.resolve(
        ToolResolvingContext(logger: createCapturingRecordLogger(logs)),
      );
      expect(instances, isEmpty);
      expect(logs.where((r) => r.level >= Level.WARNING), isEmpty);
    });
  }

  test('resolving clang does not warn about Visual Studio', () async {
    final logs = <LogRecord>[];
    await clang.defaultResolver!.resolve(
      ToolResolvingContext(logger: createCapturingRecordLogger(logs)),
    );
    expect(
      logs.where((r) => r.message.contains('Visual Studio installation')),
      isEmpty,
    );
  });
}
