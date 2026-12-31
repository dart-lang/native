// Copyright (c) 2025, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';

import 'package:hooks_runner/hooks_runner.dart';
import 'package:test/test.dart';

import '../helpers.dart';
import 'helpers.dart';

const Timeout longTimeout = Timeout(Duration(minutes: 5));

void main() {
  test(
    'hooks have access to http proxy variable',
    timeout: longTimeout,
    () async {
      final server = await HttpServer.bind(InternetAddress.anyIPv4, 0);
      server.listen((request) async {
        expect(request.headers.host, 'testing_proxy.dart.dev');
        expect(request.uri.path, '/test_asset');

        final response = request.response;
        response.statusCode = 200;
        response.writeln('test body response');
        await response.close();
      });

      addTearDown(server.close);
      final port = server.port;

      await inTempDir((tempUri) async {
        await copyTestProjects(targetUri: tempUri);
        final packageUri = tempUri.resolve('download_assets/');
        await runPubGet(workingDirectory: packageUri, logger: logger);

        final result = await runProcess(
          executable: dartExecutable,
          arguments: [
            pkgNativeAssetsBuilderUri
                .resolve('test/build_runner/build_process_helper.dart')
                .toFilePath(),
            packageUri.toFilePath(),
          ],
          workingDirectory: packageUri,
          logger: logger,
          environment: {'HTTP_PROXY': 'localhost:$port'},
        );
        expect(result.exitCode, 0);
      });
    },
  );

  test('includeHookEnvironmentVariable allows Ccache variables', () {
    expect(
      NativeAssetsBuildRunner.includeHookEnvironmentVariable('CCACHE_DIR'),
      isTrue,
    );
    expect(
      NativeAssetsBuildRunner.includeHookEnvironmentVariable('CCACHE_DISABLE'),
      isTrue,
    );
    expect(
      NativeAssetsBuildRunner.includeHookEnvironmentVariable('NOT_CCACHE'),
      isFalse,
    );
  });

  test('includeHookEnvironmentVariable allows standard variables', () {
    expect(
      NativeAssetsBuildRunner.includeHookEnvironmentVariable('PATH'),
      isTrue,
    );
    expect(
      NativeAssetsBuildRunner.includeHookEnvironmentVariable('PATHEXT'),
      isTrue,
    );
    expect(
      NativeAssetsBuildRunner.includeHookEnvironmentVariable('PKG_CONFIG_PATH'),
      isTrue,
    );
    expect(
      NativeAssetsBuildRunner.includeHookEnvironmentVariable('HOME'),
      isTrue,
    );
    expect(
      NativeAssetsBuildRunner.includeHookEnvironmentVariable('ANDROID_HOME'),
      isTrue,
    );
    expect(
      NativeAssetsBuildRunner.includeHookEnvironmentVariable('DEVELOPER_DIR'),
      isTrue,
    );
    expect(
      NativeAssetsBuildRunner.includeHookEnvironmentVariable('SDKROOT'),
      isTrue,
    );
    expect(
      NativeAssetsBuildRunner.includeHookEnvironmentVariable('JAVA_HOME'),
      isTrue,
    );
  });

  test('includeHookEnvironmentVariable allows NIX_ variables', () {
    expect(
      NativeAssetsBuildRunner.includeHookEnvironmentVariable('NIX_CC'),
      isTrue,
    );
  });

  test('includeHookEnvironmentVariable allows Rust variables', () {
    expect(
      NativeAssetsBuildRunner.includeHookEnvironmentVariable('CARGO_HOME'),
      isTrue,
    );
    expect(
      NativeAssetsBuildRunner.includeHookEnvironmentVariable('RUSTUP_HOME'),
      isTrue,
    );
  });

  test('includeHookEnvironmentVariable allows specific pub variables', () {
    expect(
      NativeAssetsBuildRunner.includeHookEnvironmentVariable('PUB_CACHE'),
      isTrue,
    );
    expect(
      NativeAssetsBuildRunner.includeHookEnvironmentVariable('PUB_HOSTED_URL'),
      isTrue,
    );
    expect(
      NativeAssetsBuildRunner.includeHookEnvironmentVariable('PUB_TOKEN'),
      isFalse,
    );
    expect(
      NativeAssetsBuildRunner.includeHookEnvironmentVariable('PUB_ENVIRONMENT'),
      isFalse,
    );
  });
}
