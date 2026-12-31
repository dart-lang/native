// Copyright (c) 2024, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'package:test/test.dart';

import '../helpers.dart';
import 'helpers.dart';

const Timeout longTimeout = Timeout(Duration(minutes: 5));

void main() async {
  test(
    'Test hook using published versions of hooks and native_toolchain_c',
    timeout: longTimeout,
    () async {
      await inTempDir((tempUri) async {
        await copyTestProjects(targetUri: tempUri);
        final packageUri = tempUri.resolve('native_add_version_skew/');

        // First, run `pub get`, we need pub to resolve our dependencies.
        await runPubGet(workingDirectory: packageUri, logger: logger);

        {
          final result = (await build(
            packageUri,
            logger,
            dartExecutable,
            buildAssetTypes: [.code],
          )).success;
          expect(result.encodedAssets.length, 1);
        }
      }, useSpacesInPath: false);
    },
  );

  test(
    'Test hook using a too old version of native_assets_cli',
    timeout: longTimeout,
    () async {
      await inTempDir((tempUri) async {
        await copyTestProjects(targetUri: tempUri);
        final packageUri = tempUri.resolve('native_add_version_skew_2/');

        // First, run `pub get`, we need pub to resolve our dependencies.
        await runPubGet(workingDirectory: packageUri, logger: logger);

        final logMessages = <String>[];
        final result = await buildCodeAssets(
          packageUri,
          capturedLogs: logMessages,
        );
        expect(result.isFailure, isTrue);
        expect(
          logMessages.join('\n'),
          stringContainsInOrder(['Unhandled exception']),
        );
      }, useSpacesInPath: false);
    },
  );
}
