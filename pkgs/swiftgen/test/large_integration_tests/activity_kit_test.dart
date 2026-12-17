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

    // Error / LocalizedError conformance extensions emit iOS 8.0 availability
    // inside newer error types, and CustomNSError redeclares `errorDomain`:
    // https://github.com/dart-lang/native/issues/3921
    const errorExtensionProperties = {
      'errorDomain',
      'localizedDescription',
      'errorDescription',
      'failureReason',
      'recoverySuggestion',
      'helpAnchor',
    };

    bool shouldIncludeCompound(Compound node) =>
        !isGenericOrNestedInGeneric(node) && !hasDoublyNestedTypes(node);

    await generateAndVerifyAppleFramework(
      module: 'ActivityKit',
      target: await Target.iOSArm64Latest(),
      visitors: [
        Visitor(
          swiftClass: (node) {
            if (shouldIncludeCompound(node)) node.isIncluded = true;
          },
          struct: (node) {
            if (shouldIncludeCompound(node)) node.isIncluded = true;
          },
          enumClass: (node) {
            if (shouldIncludeCompound(node)) node.isIncluded = true;
          },
          func: (node) => node.isIncluded = true,
          global: (node) => node.isIncluded = true,
          property: (node) {
            if (node.parent is Extension &&
                errorExtensionProperties.contains(node.originalName)) {
              node.isIncluded = false;
            }
          },
          initializer: (node) {
            if (isImplicitStructInitializer(node)) {
              node.isIncluded = false;
            }
          },
        ),
      ],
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
