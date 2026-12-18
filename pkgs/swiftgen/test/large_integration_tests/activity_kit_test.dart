// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

@TestOn('mac-os')
@Timeout(Duration(minutes: 5))
library;

import 'package:swiftgen/swiftgen.dart';
import 'package:test/test.dart';

import 'util.dart';

void main() {
  test('ActivityKit bindings', () async {
    // Generic types (and types nested inside them) are not supported yet:
    // https://github.com/dart-lang/native/issues/3920
    bool isGenericOrNestedInGeneric(Compound node) {
      for (
        Compound? current = node;
        current != null;
        current = current.parent
      ) {
        if (current.originalName == 'Activity' ||
            current.originalName == 'ActivityContent') {
          return true;
        }
      }
      return false;
    }

    void excludeGeneric(Compound node) {
      if (isGenericOrNestedInGeneric(node)) {
        node.isIncluded = false;
      }
    }

    await generateAndVerifyAppleFramework(
      module: 'ActivityKit',
      target: await Target.iOSArm64Latest(),
      visitor: Visitor(
        swiftClass: excludeGeneric,
        struct: excludeGeneric,
        enumClass: excludeGeneric,
        property: (node) {
          // CustomNSError conformance extension redeclares `errorDomain`:
          // https://github.com/dart-lang/native/issues/3921
          if (node.parent is Extension && node.originalName == 'errorDomain') {
            node.isIncluded = false;
          }
        },
      ),
      expectedSymbols: const [
        'ActivityAuthorizationInfoWrapper',
        'ActivityAuthorizationErrorWrapper',
        'ActivityStateWrapper',
        'ActivityUIDismissalPolicyWrapper',
        'AlertConfigurationWrapper',
        'AlertSoundWrapper',
        'PushTypeWrapper',
      ],
    );
  });
}
