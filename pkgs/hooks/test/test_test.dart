// Copyright (c) 2025, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';

import 'package:code_assets/code_assets.dart';
import 'package:data_assets/data_assets.dart';
import 'package:hooks/hooks.dart';
import 'package:hooks/src/validation.dart';
import 'package:record_use/record_use.dart';
import 'package:test/test.dart';

void main() {
  test('throws on output error', () async {
    final testResult = testBuildHook(
      mainMethod: (args) async {
        await build(args, (input, output) async {
          output.assets.code.add(
            CodeAsset(
              package: 'foreign_package',
              name: 'foo.dart',
              linkMode: DynamicLoadingSystem(Uri.parse('libbrokenstuff.so')),
            ),
          );
        });
      },
      extensions: [
        CodeAssetExtension(
          targetArchitecture: Architecture.current,
          targetOS: OS.current,
          linkModePreference: LinkModePreference.preferDynamic,
          macOS: OS.current == OS.macOS
              ? MacOSCodeConfig(deploymentVersion: AppleVersion(13))
              : null,
        ),
      ],
      check: expectAsync2((_, _) {}, count: 0),
    );

    expect(
      testResult,
      throwsA(
        isA<ValidationFailure>()
            .having(
              (e) => e.message,
              'message',
              contains(
                'output validation issues: [Code asset '
                '"package:foreign_package/foo.dart" does not start with '
                // We don't know the expected prefix here because this test can
                // be run from the hooks package or the workspace. We just want
                // to assert some message related to outputs gets thrown.
                '"package:',
              ),
            )
            .having(
              (e) => e.toString(),
              'toString',
              contains('output validation issues:'),
            ),
      ),
    );
  });

  test('ProtocolExtension default implementations', () async {
    final ext = _EmptyExtension();
    final buildInputBuilder = BuildInputBuilder();
    final linkInputBuilder = LinkInputBuilder();
    ext.setupBuildInput(buildInputBuilder);
    ext.setupLinkInput(linkInputBuilder);
    expect(await ext.validateApplicationAssets([]), isEmpty);
    expect(ext.outputFiles([]), isEmpty);
  });

  group('testLinkHook', () {
    test('runs link hook with assets and recorded uses', () async {
      final tempDir = await Directory.systemTemp.createTemp('test_link_hook_');
      addTearDown(() => tempDir.deleteSync(recursive: true));

      final dataFile = File.fromUri(tempDir.uri.resolve('hello.txt'))
        ..writeAsStringSync('hello');
      final recordedUsesFile = File.fromUri(
        tempDir.uri.resolve('recorded_uses.json'),
      )..writeAsStringSync('{"metadata":{"version":"0.4.0","comment":""}}');

      final inputAsset = DataAsset(
        package: 'my_pkg',
        name: 'hello.txt',
        file: dataFile.uri,
      ).encode();

      var checked = false;
      await testLinkHook(
        mainMethod: (args) async {
          await link(args, (input, output) async {
            expect(input.recordedUses, isA<Recordings>());
            expect(input.assets.encodedAssets, hasLength(1));
            expect(
              Directory.fromUri(input.outputDirectory).existsSync(),
              isTrue,
            );
            output.assets.data.addAll(input.assets.data);
          });
        },
        extensions: [DataAssetsExtension()],
        assets: [inputAsset],
        recordedUsesFile: recordedUsesFile.uri,
        check: (input, output) {
          checked = true;
          expect(output.assets.data, hasLength(1));
          expect(output.assets.data.single.name, 'hello.txt');
        },
      );
      expect(checked, isTrue);
    });

    test('throws on missing recordedUsesFile', () async {
      final ts = DateTime.now().microsecondsSinceEpoch;
      final missing = Directory.systemTemp.uri.resolve(
        'does_not_exist_recorded_uses_$ts.json',
      );
      await expectLater(
        testLinkHook(
          mainMethod: (args) async {
            await link(args, (input, output) async {});
          },
          extensions: const [],
          recordedUsesFile: missing,
          check: expectAsync2((_, _) {}, count: 0),
        ),
        throwsA(
          isA<ValidationFailure>().having(
            (e) => e.message,
            'message',
            contains('does not exist as a file'),
          ),
        ),
      );
    });

    test('throws on link output error', () async {
      final missingFile = Directory.systemTemp.uri.resolve(
        'missing_data_${DateTime.now().microsecondsSinceEpoch}.txt',
      );
      await expectLater(
        testLinkHook(
          mainMethod: (args) async {
            await link(args, (input, output) async {
              output.assets.data.add(
                DataAsset(
                  package: input.packageName,
                  name: 'missing.txt',
                  file: missingFile,
                ),
              );
            });
          },
          extensions: [DataAssetsExtension()],
          check: expectAsync2((_, _) {}, count: 0),
        ),
        throwsA(
          isA<ValidationFailure>().having(
            (e) => e.message,
            'message',
            contains('Encountered link output validation issues:'),
          ),
        ),
      );
    });
  });
}

final class _EmptyExtension extends ProtocolExtension {}
