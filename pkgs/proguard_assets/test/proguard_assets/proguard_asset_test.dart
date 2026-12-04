// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';

import 'package:hooks/hooks.dart';
import 'package:proguard_assets/proguard_assets.dart';
import 'package:test/test.dart';

void main() {
  test('ProguardAsset encode/decode round-trip and equality', () {
    final uri = Directory.systemTemp.uri.resolve('rules.pro');
    final asset = ProguardAsset(file: uri, name: 'jni.pro', package: 'jni');
    expect(asset.id, 'package:jni/jni.pro');

    final encoded = asset.encode();
    expect(encoded.type, ProguardAssetType.type);
    expect(encoded.isProguardAsset, isTrue);

    final decoded = encoded.asProguardAsset;
    expect(decoded, equals(asset));
    expect(decoded.hashCode, equals(asset.hashCode));
    expect(decoded.toString(), contains('jni.pro'));
  });

  test('testProguardBuildHook emits and validates asset', () async {
    await testProguardBuildHook(
      mainMethod: (args) async {
        await build(args, (input, output) async {
          expect(input.config.buildProguardAssets, isTrue);
          final file = input.outputDirectory.resolve('build.pro');
          await File.fromUri(file).writeAsString('-keep class com.example.A\n');
          output.assets.proguard.add(
            ProguardAsset(
              package: input.packageName,
              name: 'build.pro',
              file: file,
            ),
          );
        });
      },
      check: (input, output) {
        expect(output.assets.proguard, hasLength(1));
        expect(output.assets.proguard.single.name, 'build.pro');
      },
    );
  });

  test('testProguardBuildHook rejects foreign package name', () async {
    await expectLater(
      testProguardBuildHook(
        mainMethod: (args) async {
          await build(args, (input, output) async {
            final file = input.outputDirectory.resolve('build.pro');
            await File.fromUri(file).writeAsString('');
            output.assets.proguard.add(
              ProguardAsset(
                package: 'other_package',
                name: 'build.pro',
                file: file,
              ),
            );
          });
        },
        check: expectAsync2((_, _) {}, count: 0),
      ),
      throwsA(
        predicate<Object>(
          (e) => e.toString().contains('must have package name'),
        ),
      ),
    );
  });

  test('testProguardLinkHook runs enabled and disabled modes', () async {
    await testProguardLinkHook(
      mainMethod: (args) async {
        await link(args, (input, output) async {
          if (!input.config.buildProguardAssets) return;
          final file = input.outputDirectory.resolve('link.pro');
          await File.fromUri(file).writeAsString('-keep class com.example.B\n');
          output.assets.proguard.add(
            ProguardAsset(
              package: input.packageName,
              name: 'link.pro',
              file: file,
            ),
          );
        });
      },
      check: (input, output) {
        expect(output.assets.proguard, hasLength(1));
        expect(
          File.fromUri(output.assets.proguard.single.file).readAsStringSync(),
          '-keep class com.example.B\n',
        );
      },
    );

    await testProguardLinkHook(
      buildProguardAssets: false,
      mainMethod: (args) async {
        await link(args, (input, output) async {
          if (!input.config.buildProguardAssets) return;
          fail('Should not emit assets when disabled');
        });
      },
      check: (input, output) {
        expect(input.config.buildProguardAssets, isFalse);
        expect(output.assets.proguard, isEmpty);
      },
    );
  });

  test(
    'testProguardLinkHook forwards input assets and rejects duplicates',
    () async {
      final tempDir = await Directory.systemTemp.createTemp('proguard_test_');
      addTearDown(() => tempDir.deleteSync(recursive: true));
      final file = File.fromUri(tempDir.uri.resolve('a.pro'))
        ..writeAsStringSync('-keep class a.B\n');
      final inputAsset = ProguardAsset(
        package: 'dep_pkg',
        name: 'a.pro',
        file: file.uri,
      );

      await testProguardLinkHook(
        assets: [inputAsset.encode()],
        mainMethod: (args) async {
          await link(args, (input, output) async {
            output.assets.proguard.addAll(input.assets.proguard);
          });
        },
        check: (input, output) {
          expect(output.assets.proguard, [inputAsset]);
        },
      );

      await expectLater(
        testProguardLinkHook(
          mainMethod: (args) async {
            await link(args, (input, output) async {
              output.assets.proguard.addAll([inputAsset, inputAsset]);
            });
          },
          check: expectAsync2((_, _) {}, count: 0),
        ),
        throwsA(
          predicate<Object>(
            (e) => e.toString().contains('More than one ProGuard asset'),
          ),
        ),
      );
    },
  );

  test('ProguardAssetsExtension.outputFiles yields only proguard files', () {
    final ext = ProguardAssetsExtension();
    final file = Directory.systemTemp.uri.resolve('r.pro');
    final asset = ProguardAsset(package: 'jni', name: 'r.pro', file: file);
    final other = EncodedAsset('other/type', const {});
    expect(ext.outputFiles([asset.encode(), other]).toList(), [file]);
  });

  test('validation rejects missing file and syntax error', () async {
    final ts = DateTime.now().microsecondsSinceEpoch;
    final missing = Directory.systemTemp.uri.resolve('nonexistent_$ts.pro');
    await expectLater(
      testProguardLinkHook(
        mainMethod: (args) async {
          await link(args, (input, output) async {
            output.assets.proguard.add(
              ProguardAsset(
                package: input.packageName,
                name: 'missing.pro',
                file: missing,
              ),
            );
          });
        },
        check: expectAsync2((_, _) {}, count: 0),
      ),
      throwsA(
        predicate<Object>(
          (e) => e.toString().contains('does not exist as a file'),
        ),
      ),
    );

    await expectLater(
      testProguardLinkHook(
        mainMethod: (args) async {
          await link(args, (input, output) async {
            output.assets.addEncodedAsset(
              EncodedAsset(ProguardAssetType.type, const {'name': 'bad'}),
            );
          });
        },
        check: expectAsync2((_, _) {}, count: 0),
      ),
      throwsA(
        predicate<Object>(
          (e) => e.toString().contains('Semantic validation skipped'),
        ),
      ),
    );
  });
}
