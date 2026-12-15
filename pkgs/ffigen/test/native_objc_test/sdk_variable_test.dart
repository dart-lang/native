// Copyright (c) 2025, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

// Objective C support is only available on mac.
@TestOn('mac-os')
import 'dart:ffi';
import 'dart:io';

import 'package:ffigen/ffigen.dart';
import 'package:ffigen/src/config_provider/utils.dart';
import 'package:ffigen/src/header_parser.dart' show parse;
import 'package:path/path.dart' as path;
import 'package:test/test.dart';
import '../test_utils.dart';
import 'sdk_variable_config.dart' as sdk_variable_config;
import 'util.dart';

void main() {
  group('SDK variable', () {
    late final String bindings;
    setUpAll(() {
      final config = sdk_variable_config.getConfig(
        Uri.file(packagePathForTests),
      );
      bindings = parse(testContext(config)).generate();
    });

    test('XCODE', () {
      expect(bindings, contains('extension type NSColorPicker.'));
    });

    test('IOS_SDK', () {
      expect(bindings, contains('extension type UIPickerView.'));
    });

    test('MACOS_SDK', () {
      expect(bindings, contains('extension type NSTextList.'));
    });

    test('iOS target and sysroot with -fmodules', () {
      final tempDir = Directory.systemTemp.createTempSync('ffigen_ios_sdk_');
      addTearDown(() => tempDir.deleteSync(recursive: true));

      final headerFile = File(path.join(tempDir.path, 'ios_view.h'))
        ..writeAsStringSync('''
@import UIKit;

@interface Foo : UIView
@end
''');

      final iosVersion = firstLineOfStdout('xcrun', [
        '--sdk',
        'iphoneos',
        '--show-sdk-version',
      ]);
      final config = FfiGenerator(
        output: Output(
          dart: DartOutput(
            path: Uri.file(path.join(tempDir.path, 'ios_view_bindings.dart')),
          ),
          style: const NativeExternalBindings(
            assetId: 'package:ffigen/objc_test',
          ),
        ),
        input: Input(
          entryPoints: [headerFile.uri],
          compilerOptions: [
            '-target',
            'arm64-apple-ios$iosVersion',
            '-isysroot',
            iosSdkPath,
            '-fmodules',
          ],
          appendCompilerOptions: true,
        ),
        objectiveC: const ObjectiveC(),
        visitors: [
          Visitor(
            objCInterface: (node) {
              node.isIncluded = node.originalName == 'Foo';
            },
          ),
        ],
      );

      final context = testContext(config);
      final generated = parse(context).generate();
      expect(context.hasSourceErrors, isFalse);
      expect(generated, contains('extension type Foo.'));
      expect(generated, contains('extension type UIView.'));
    });
  });
}
