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
  test('WidgetKit bindings', () async {
    // Generic types are not supported yet:
    // https://github.com/dart-lang/native/issues/3920
    const genericTypes = {
      'ControlWidgetButton',
      'ControlWidgetToggle',
      'WidgetRelevanceAttribute',
      'WidgetRelevance',
      'IntentConfiguration',
      'StaticConfiguration',
      'IntentRecommendation',
      'AppIntentConfiguration',
      'AppIntentRecommendation',
      'StaticControlConfiguration',
      'AppIntentControlConfiguration',
      'Timeline',
    };

    await generateAndVerifyAppleFramework(
      module: 'WidgetKit',
      visitors: [
        Visitor(
          swiftClass: (node) => node.isIncluded = true,
          struct: (node) {
            if (!genericTypes.contains(qualifiedName(node))) {
              node.isIncluded = true;
            }
          },
          enumClass: (node) => node.isIncluded = true,
          func: (node) => node.isIncluded = true,
          global: (node) => node.isIncluded = true,
          property: (node) {
            // Conflicts with NSObject.description / debugDescription:
            // https://github.com/dart-lang/native/issues/3921
            if (node.originalName == 'description' ||
                node.originalName == 'debugDescription') {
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
        'WidgetCenterWrapper',
        'WidgetInfoWrapper',
        'WidgetFamilyWrapper',
        'TimelineReloadPolicyWrapper',
        'TimelineEntryRelevanceWrapper',
        'TimelineProviderContextWrapper',
      ],
    );
  });
}
