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
  test('CryptoKit bindings', () async {
    // Generic types are not supported yet:
    // https://github.com/dart-lang/native/issues/3920
    const genericTypes = {'HashedAuthenticationCode', 'HKDF', 'HMAC'};

    bool shouldIncludeCompound(Compound node) =>
        !genericTypes.contains(qualifiedName(node)) &&
        !hasCaselessEnumAncestor(node);

    await generateAndVerifyAppleFramework(
      module: 'CryptoKit',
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
            // Conflicts with NSObject.description (missing `override`):
            // https://github.com/dart-lang/native/issues/3921
            if (node.originalName == 'description') {
              node.isIncluded = false;
              return;
            }
            // Error conformance extension emits `localizedDescription` with
            // macOS 10.10 availability inside newer error types.
            if (node.parent is Extension &&
                node.originalName == 'localizedDescription') {
              node.isIncluded = false;
            }
          },
          method: (node) {
            // Conflicts with NSObject.finalize() ObjC selector:
            // https://github.com/dart-lang/native/issues/3921
            if (node.originalName == 'finalize' && node.params.isEmpty) {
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
        'CryptoKitErrorWrapper',
        'CryptoKitASN1ErrorWrapper',
        'SHA256Wrapper',
        'SHA256DigestWrapper',
        'SHA384Wrapper',
        'SHA384DigestWrapper',
        'SHA512Wrapper',
        'SHA512DigestWrapper',
        'SymmetricKeyWrapper',
        'SymmetricKeySizeWrapper',
        'SharedSecretWrapper',
      ],
    );
  });
}
