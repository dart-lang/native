// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:convert';

import 'package:swift2objc/src/parser/json.dart';
import 'package:swift2objc/src/parser/parse_initializer.dart';
import 'package:test/test.dart';

void main() {
  bool isFailable(String afterInit) => parseIsFailableInit(
    'id',
    Json(
      jsonDecode('''
      [
        { "kind": "keyword", "spelling": "init" },
        { "kind": "text", "spelling": "$afterInit" }
      ]
      '''),
    ),
  );

  test('Failable initializers', () {
    expect(isFailable('?('), isTrue);
    expect(isFailable('!('), isTrue);
    expect(isFailable('?()'), isTrue);
    expect(isFailable('!()'), isTrue);
  });

  test('Non-failable initializers', () {
    expect(isFailable('('), isFalse);
    expect(isFailable('()'), isFalse);
  });
}
