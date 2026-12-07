// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'package:jnigen/jnigen.dart';
import 'package:jnigen/src/tools/android_sdk_tools.dart';
import 'package:test/test.dart';

Uri sdkRoot(Map<String, String> environment) =>
    AndroidSdkTools.getAndroidSdkRoot(environment: environment);

void main() {
  test('AndroidSdk accepts versions without sdkRoot', () {
    final sdk = AndroidSdk(versions: [34]);
    expect(sdk.sdkRoot, isNull);
  });

  group('getAndroidSdkRoot', () {
    test('reads ANDROID_HOME', () {
      expect(
          sdkRoot({'ANDROID_HOME': '/home/sdk'}), Uri.directory('/home/sdk'));
    });

    test('reads ANDROID_SDK_ROOT', () {
      expect(sdkRoot({'ANDROID_SDK_ROOT': '/root/sdk'}),
          Uri.directory('/root/sdk'));
    });

    test('prefers ANDROID_HOME over ANDROID_SDK_ROOT', () {
      expect(
        sdkRoot({'ANDROID_HOME': '/home/sdk', 'ANDROID_SDK_ROOT': '/root/sdk'}),
        Uri.directory('/home/sdk'),
      );
    });

    test('skips an empty ANDROID_HOME', () {
      expect(
        sdkRoot({'ANDROID_HOME': '', 'ANDROID_SDK_ROOT': '/root/sdk'}),
        Uri.directory('/root/sdk'),
      );
    });

    for (final environment in [
      <String, String>{},
      {'ANDROID_HOME': '', 'ANDROID_SDK_ROOT': ''},
    ]) {
      test('throws when unset: $environment', () {
        expect(
          () => sdkRoot(environment),
          throwsA(isA<SdkNotFoundException>().having(
            (e) => e.message,
            'message',
            contains('ANDROID_HOME'),
          )),
        );
      });
    }
  });
}
