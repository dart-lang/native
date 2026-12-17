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
  test('CoreLocation bindings', () async {
    await generateAndVerifyAppleFramework(
      module: 'CoreLocation',
      visitors: [
        Visitor(
          swiftClass: (node) => node.isIncluded = true,
          struct: (node) {
            // Doubly-nested types (e.g. `CLLocationUpdate.Updates.Iterator`,
            // `CLMonitor.Events.Iterator`) lose outer type qualification:
            // https://github.com/dart-lang/native/issues/1931
            if (!hasDoublyNestedTypes(node)) {
              node.isIncluded = true;
            }
          },
          enumClass: (node) => node.isIncluded = true,
          func: (node) => node.isIncluded = true,
          global: (node) => node.isIncluded = true,
          property: (node) {
            // Extension on CLError redeclares `errorDomain` (already on
            // CLError) and emits duplicate `errorCode` properties:
            // https://github.com/dart-lang/native/issues/3921
            if (node.parent case final Extension ext
                when ext.extendedType.originalName == 'CLError' &&
                    (node.originalName == 'errorDomain' ||
                        node.originalName == 'errorCode')) {
              node.isIncluded = false;
              return;
            }
            // CLMonitor is a Swift actor; actor-isolated property access is
            // implicitly async:
            // https://github.com/dart-lang/native/issues/2052
            final owner = enclosingCompound(node.parent);
            if (owner != null &&
                qualifiedName(owner) == 'CLMonitor' &&
                node.originalName == 'events') {
              node.isIncluded = false;
            }
          },
          method: (node) {
            // CLMonitor is a Swift actor; calls to actor-isolated methods from
            // outside the actor are implicitly async:
            // https://github.com/dart-lang/native/issues/2052
            final owner = enclosingCompound(node.parent);
            if (owner != null &&
                qualifiedName(owner) == 'CLMonitor' &&
                (node.originalName == 'record' ||
                    node.originalName == 'remove')) {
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
        'CLLocationManagerWrapper',
        'CLGeocoderWrapper',
        'CLPlacemarkWrapper',
        'CLMonitorWrapper',
        'CLLocationUpdateWrapper',
        'CLAuthorizationStatusWrapper',
        'CLErrorWrapper',
        'GlobalsWrapper',
      ],
    );
  });
}
