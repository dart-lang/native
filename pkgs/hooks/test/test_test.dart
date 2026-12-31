// Copyright (c) 2025, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

// ignore_for_file: experimental_member_use

import 'dart:io';

import 'package:code_assets/code_assets.dart';
import 'package:hooks/hooks.dart';
import 'package:hooks/src/validation.dart';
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

    final doctorExt = _EmptyDoctorExtension();
    final doctorInputBuilder = DoctorInputBuilder();
    doctorExt.setupDoctorInput(doctorInputBuilder);
    expect(
      await doctorExt.validateDoctorInput(doctorInputBuilder.build()),
      isEmpty,
    );
  });

  test('testDoctorHook', () async {
    await testDoctorHook(
      mainMethod: (args) async {
        await doctor(args, (input, output) async {
          final extensions =
              input.config.json['extensions'] as Map<String, Object?>?;
          final testValue = extensions?['test_ext'] as String?;
          final customMsg = input.userDefines['custom_msg'] as String?;
          output.addValidation(
            DoctorValidationResult(
              title: 'Doctor check',
              type: .success,
              statusInfo: 'OK ($testValue)',
              messages: [DoctorValidationMessage(customMsg ?? 'All good')],
            ),
          );
        });
      },
      userDefines: PackageUserDefines(
        workspacePubspec: PackageUserDefinesSource(
          defines: {'custom_msg': 'Custom good'},
          basePath: Directory.current.uri,
        ),
      ),
      extensions: [_TestDoctorExtension('enabled')],
      check: expectAsync2((input, output) {
        expect(output.validations, hasLength(1));
        expect(output.validations.single.type, DoctorValidationType.success);
        expect(output.validations.single.statusInfo, 'OK (enabled)');
        expect(
          output.validations.single.messages.single.message,
          'Custom good',
        );
      }),
    );
  });

  test('testDoctorHook throws on output error', () async {
    late Uri outputFile;
    final testResult = testDoctorHook(
      mainMethod: (args) async {
        await doctor(args, (input, output) async {
          outputFile = input.outputFile;
        });
        File.fromUri(outputFile).writeAsStringSync('{"validations": 123}');
      },
      check: expectAsync2((_, _) {}, count: 0),
    );

    expect(
      testResult,
      throwsA(
        isA<ValidationFailure>().having(
          (e) => e.message,
          'message',
          contains('Encountered doctor output validation issues:'),
        ),
      ),
    );
  });

  test('testDoctorHook catches exit without terminating test runner', () async {
    await expectLater(
      testDoctorHook(
        mainMethod: (args) async {
          await doctor(args, (input, output) async {
            output.json['validations'] = [
              <String, Object?>{'type': 'success'},
            ];
          });
        },
        check: expectAsync2((_, _) {}, count: 0),
      ),
      throwsA(
        isA<ValidationFailure>().having(
          (e) => e.message,
          'message',
          contains('exit code 1'),
        ),
      ),
    );
  });
}

final class _EmptyExtension extends ProtocolExtension {}

final class _EmptyDoctorExtension extends DoctorProtocolExtension {}

final class _TestDoctorExtension extends DoctorProtocolExtension {
  final String value;
  _TestDoctorExtension(this.value);

  @override
  void setupDoctorInput(DoctorInputBuilder input) {
    final extensions =
        input.config.json.putIfAbsent('extensions', () => <String, Object?>{})
            as Map<String, Object?>;
    extensions['test_ext'] = value;
  }
}
