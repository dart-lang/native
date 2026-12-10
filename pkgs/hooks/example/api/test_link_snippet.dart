// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

// dart format width=76

// snippet-start
import 'package:hooks/hooks.dart';
import 'package:test/test.dart';

void main() {
  test('test my link hook', () async {
    await testLinkHook(
      mainMethod: (args) {},
      check: (input, output) {},
      extensions: [],
    );
  });
}

// snippet-end
