// Copyright (c) 2024, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

// ignore_for_file: experimental_member_use

import 'dart:io';
import 'dart:typed_data';

import 'package:code_assets/code_assets.dart';
import 'package:code_assets/src/code_assets/validation.dart';
import 'package:hooks/hooks.dart';
import 'package:test/test.dart';

import '../../../hooks/test/helpers.dart';

void main() {
  late Uri tempUri;
  late Uri outDirUri;
  late Uri outDirSharedUri;
  late String packageName;
  late Uri packageRootUri;

  setUp(() async {
    tempUri = (await Directory.systemTemp.createTemp()).uri;
    outDirUri = tempUri.resolve('out/');
    await Directory.fromUri(outDirUri).create();
    outDirSharedUri = tempUri.resolve('out_shared/');
    await Directory.fromUri(outDirSharedUri).create();
    packageName = 'my_package';
    packageRootUri = tempUri.resolve('$packageName/');
    await Directory.fromUri(packageRootUri).create();
  });

  tearDown(() async {
    await Directory.fromUri(tempUri).delete(recursive: true);
  });

  BuildInputBuilder makeBuildInputBuilder() {
    final inputBuilder = BuildInputBuilder()
      ..setupShared(
        packageName: packageName,
        packageRoot: tempUri,
        outputFile: tempUri.resolve('output.json'),
        outputDirectoryShared: outDirSharedUri,
      )
      ..config.setupBuild(linkingEnabled: false);
    return inputBuilder;
  }

  BuildInput makeCodeBuildInput({
    LinkModePreference linkModePreference = LinkModePreference.dynamic,
  }) {
    final builder = makeBuildInputBuilder()
      ..addExtension(
        CodeAssetExtension(
          targetOS: OS.linux,
          targetArchitecture: Architecture.arm64,
          linkModePreference: linkModePreference,
        ),
      );
    return builder.build();
  }

  LinkInputBuilder makeLinkInputBuilder() {
    final inputBuilder = LinkInputBuilder()
      ..setupShared(
        packageName: packageName,
        packageRoot: tempUri,
        outputFile: tempUri.resolve('output.json'),
        outputDirectoryShared: outDirSharedUri,
      );
    return inputBuilder;
  }

  LinkInput makeCodeLinkInput({
    LinkModePreference linkModePreference = LinkModePreference.dynamic,
  }) {
    final builder = makeLinkInputBuilder()
      ..addExtension(
        CodeAssetExtension(
          targetOS: OS.linux,
          targetArchitecture: Architecture.arm64,
          linkModePreference: linkModePreference,
        ),
      );
    return builder.build();
  }

  test('file not set', () async {
    final input = makeCodeBuildInput();
    final outputBuilder = BuildOutputBuilder();
    outputBuilder.assets.code.add(
      CodeAsset(
        package: input.packageName,
        name: 'foo.dylib',
        linkMode: DynamicLoadingBundled(),
      ),
    );
    final errors = await validateCodeAssetBuildOutput(
      input,
      outputBuilder.build(),
    );
    expect(
      errors,
      contains(contains("No value was provided for 'assets.0.encoding.file'.")),
    );
  });

  for (final (linkModePreference, linkMode) in [
    (LinkModePreference.static, DynamicLoadingBundled()),
    (LinkModePreference.dynamic, StaticLinking()),
  ]) {
    test('native code asset wrong linking $linkModePreference', () async {
      final input = makeCodeBuildInput(linkModePreference: linkModePreference);
      final outputBuilder = BuildOutputBuilder();
      final assetFile = File.fromUri(outDirUri.resolve('foo.dylib'));
      await assetFile.writeAsBytes([1, 2, 3]);
      outputBuilder.assets.code.add(
        CodeAsset(
          package: input.packageName,
          name: 'foo.dart',
          file: assetFile.uri,
          linkMode: linkMode,
        ),
      );
      final errors = await validateCodeAssetBuildOutput(
        input,
        outputBuilder.build(),
      );
      expect(
        errors,
        contains(
          contains('which is not allowed by by the input link mode preference'),
        ),
      );
    });
  }

  test('dynamic_loading_system uri missing', () async {
    final input = makeCodeBuildInput();
    final outputBuilder = BuildOutputBuilder();
    final assetFile = File.fromUri(outDirUri.resolve('foo.dylib'));
    await assetFile.writeAsBytes([1, 2, 3]);
    outputBuilder.assets.code.add(
      CodeAsset(
        package: input.packageName,
        name: 'src/sqlite_bindings.dart',
        file: assetFile.uri,
        linkMode: DynamicLoadingSystem(
          Uri.parse(input.config.code.targetOS.dylibFileName('sqlite')),
        ),
      ),
    );
    expect(
      await validateCodeAssetBuildOutput(input, outputBuilder.build()),
      isEmpty,
    );
    traverseJson<Map<String, Object?>>(outputBuilder.json, [
      'assets',
      0,
      'encoding',
      'link_mode',
    ]).remove('uri');
    final errors = await validateCodeAssetBuildOutput(
      input,
      outputBuilder.build(),
    );
    expect(
      errors,
      contains(
        contains(
          'No value was provided for \'assets.0.encoding.link_mode.uri\'.'
          ' Expected a String.',
        ),
      ),
    );
  });

  test('duplicate dylib name', () async {
    final input = makeCodeBuildInput();
    final outputBuilder = BuildOutputBuilder();
    final fileName = input.config.code.targetOS.dylibFileName('foo');
    final assetFile = File.fromUri(outDirUri.resolve(fileName));
    await assetFile.writeAsBytes([1, 2, 3]);
    outputBuilder.assets.code.addAll([
      CodeAsset(
        package: input.packageName,
        name: 'src/foo.dart',
        file: assetFile.uri,
        linkMode: DynamicLoadingBundled(),
      ),
      CodeAsset(
        package: input.packageName,
        name: 'src/bar.dart',
        file: assetFile.uri,
        linkMode: DynamicLoadingBundled(),
      ),
    ]);
    final errors = await validateCodeAssetBuildOutput(
      input,
      outputBuilder.build(),
    );
    expect(errors, contains(contains('Duplicate dynamic library file name')));
  });

  test('duplicate asset id', () async {
    final input = makeCodeBuildInput();

    final fileName = input.config.code.targetOS.dylibFileName('foo');
    final assetFile = File.fromUri(outDirUri.resolve(fileName));
    await assetFile.writeAsBytes(_arm64ElfHeader);
    final fileName2 = input.config.code.targetOS.dylibFileName('bar');
    final assetFile2 = File.fromUri(outDirUri.resolve(fileName2));
    await assetFile2.writeAsBytes(_arm64ElfHeader);
    final duplicateAssetIdAssets = [
      CodeAsset(
        package: input.packageName,
        name: 'src/foo.dart',
        file: assetFile.uri,
        linkMode: DynamicLoadingBundled(),
      ),
      CodeAsset(
        package: input.packageName,
        name: 'src/foo.dart',
        file: assetFile2.uri,
        linkMode: DynamicLoadingBundled(),
      ),
    ];

    {
      final outputBuilder = BuildOutputBuilder();
      outputBuilder.assets.code.addAll(duplicateAssetIdAssets);
      final errors = await validateCodeAssetBuildOutput(
        input,
        outputBuilder.build(),
      );
      expect(errors, hasLength(1));
      expect(errors, contains(contains('Multiple assets with the same id')));
    }

    {
      final outputBuilder = BuildOutputBuilder();
      outputBuilder.assets.code.addAll(
        duplicateAssetIdAssets,
        routing: const ToBuildHooks(),
      );
      final errors = await validateCodeAssetBuildOutput(
        input,
        outputBuilder.build(),
      );
      expect(errors, hasLength(1));
      expect(errors, contains(contains('Multiple assets with the same id')));
    }

    {
      final outputBuilder = BuildOutputBuilder();
      outputBuilder.assets.code.addAll(
        duplicateAssetIdAssets,
        routing: const ToLinkHook('foo'),
      );
      final errors = await validateCodeAssetBuildOutput(
        input,
        outputBuilder.build(),
      );
      expect(errors, hasLength(1));
      expect(errors, contains(contains('Multiple assets with the same id')));
    }

    {
      final linkInput = makeCodeLinkInput();
      final outputBuilder = LinkOutputBuilder();
      outputBuilder.assets.code.addAll(duplicateAssetIdAssets);
      final errors = await validateCodeAssetLinkOutput(
        linkInput,
        outputBuilder.build(),
      );
      expect(errors, hasLength(1));
      expect(errors, contains(contains('Multiple assets with the same id')));
    }

    {
      final linkInput = makeCodeLinkInput();
      final outputBuilder = LinkOutputBuilder();
      outputBuilder.assets.code.addAll(
        duplicateAssetIdAssets,
        routing: const ToLinkHook('foo'),
      );
      final errors = await validateCodeAssetLinkOutput(
        linkInput,
        outputBuilder.build(),
      );
      expect(errors, hasLength(1));
      expect(errors, contains(contains('Multiple assets with the same id')));
    }

    {
      final errors = await validateCodeAssetInApplication(
        duplicateAssetIdAssets.map((e) => e.encode()).toList(),
      );
      expect(errors, hasLength(1));
      expect(errors, contains(contains('Multiple assets with the same id')));
    }
  });

  group('BuildInput.config.code validation', () {
    for (final propertyKey in ['target_version', 'target_sdk']) {
      test('Missing targetIOSVersion', () async {
        final builder = makeBuildInputBuilder()
          ..addExtension(
            CodeAssetExtension(
              targetOS: OS.iOS,
              targetArchitecture: Architecture.arm64,
              linkModePreference: LinkModePreference.dynamic,
              iOS: IOSCodeConfig(
                targetSdk: IOSSdk.iPhoneOS,
                deploymentVersion: AppleVersion(123),
              ),
            ),
          );
        traverseJson<Map<String, Object?>>(builder.json, [
          'config',
          'extensions',
          'code_assets',
          'ios',
        ]).remove(propertyKey);
        final errors = await validateCodeAssetBuildInput(
          BuildInput(builder.json),
        );
        expect(
          errors,
          contains(
            contains(
              'No value was provided for '
              '\'config.extensions.code_assets.ios.$propertyKey\'.',
            ),
          ),
        );
      });
    }

    test('Missing targetAndroidNdkApi', () async {
      final builder = makeBuildInputBuilder()
        ..addExtension(
          CodeAssetExtension(
            targetOS: OS.android,
            targetArchitecture: Architecture.arm64,
            linkModePreference: LinkModePreference.dynamic,
            android: AndroidCodeConfig(targetNdkApi: 123),
          ),
        );
      traverseJson<Map<String, Object?>>(builder.json, [
        'config',
        'extensions',
        'code_assets',
        'android',
      ]).remove('target_ndk_api');
      expect(
        await validateCodeAssetBuildInput(BuildInput(builder.json)),
        contains(
          contains(
            'No value was provided for '
            '\'config.extensions.code_assets.android.target_ndk_api\'.'
            ' Expected a int.',
          ),
        ),
      );
    });

    test('Missing config.code.macos', () async {
      final builder = makeBuildInputBuilder()
        ..addExtension(
          CodeAssetExtension(
            targetOS: OS.macOS,
            targetArchitecture: Architecture.arm64,
            linkModePreference: LinkModePreference.dynamic,
            macOS: MacOSCodeConfig(deploymentVersion: AppleVersion(123)),
          ),
        );

      traverseJson<Map<String, Object?>>(builder.json, [
        'config',
        'extensions',
        'code_assets',
        'macos',
      ]).remove('target_version');
      expect(
        await validateCodeAssetBuildInput(BuildInput(builder.json)),
        contains(
          contains(
            'No value was provided for '
            '\'config.extensions.code_assets.macos.target_version\'.'
            ' Expected a int.',
          ),
        ),
      );

      traverseJson<Map<String, Object?>>(builder.json, [
        'config',
        'extensions',
        'code_assets',
      ]).remove('macos');
      expect(
        await validateCodeAssetBuildInput(BuildInput(builder.json)),
        contains(
          contains(
            'No value was provided for '
            '\'config.extensions.code_assets.macos\'.',
          ),
        ),
      );
    });

    test('CCompilerConfig validation', () async {
      final nonExistent = outDirUri.resolve('foo baz');
      final builder = makeBuildInputBuilder()
        ..addExtension(
          CodeAssetExtension(
            targetOS: OS.windows,
            targetArchitecture: Architecture.x64,
            linkModePreference: LinkModePreference.dynamic,
            cCompiler: CCompilerConfig(
              compiler: nonExistent,
              linker: nonExistent,
              archiver: nonExistent,
              windows: WindowsCCompilerConfig(
                developerCommandPrompt: DeveloperCommandPrompt(
                  script: nonExistent,
                  arguments: [],
                ),
              ),
            ),
          ),
        );
      final errors = await validateCodeAssetBuildInput(
        BuildInput(builder.json),
      );

      bool matches(String error, String field) => RegExp(
        'BuildInput.config.code.cCompiler.$field (.*foo baz).* does not'
        ' exist.',
      ).hasMatch(error);

      expect(errors.any((e) => matches(e, 'compiler')), true);
      expect(errors.any((e) => matches(e, 'linker')), true);
      expect(errors.any((e) => matches(e, 'archiver')), true);
      expect(
        errors.any((e) => matches(e, 'windows.developerCommandPrompt.script')),
        true,
      );

      // If developer command prompt is present, it must contain the script.
      traverseJson<Map<String, Object?>>(builder.json, [
        'config',
        'extensions',
        'code_assets',
        'c_compiler',
        'windows',
        'developer_command_prompt',
      ]).remove('script');
      expect(
        await validateCodeAssetBuildInput(BuildInput(builder.json)),
        contains(
          contains(
            'No value was provided for '
            "'config.extensions.code_assets.c_compiler."
            "windows.developer_command_prompt.script'.",
          ),
        ),
      );

      // `developer_command_prompt` is optional for the case where clang is
      // used on Windows. So no syntax error is expected.

      // If target OS is Windows, CCompilerConfig if present must contain
      // the Windows config.
      traverseJson<Map<String, Object?>>(builder.json, [
        'config',
        'extensions',
        'code_assets',
        'c_compiler',
      ]).remove('windows');
      expect(
        await validateCodeAssetBuildInput(BuildInput(builder.json)),
        contains(
          contains(
            'No value was provided for '
            "'config.extensions.code_assets.c_compiler.windows'.",
          ),
        ),
      );
    });

    test('validation functions do not throw and return no errors when '
        'buildCodeAssets is false', () async {
      final buildInputBuilder = makeBuildInputBuilder();
      final buildInput = BuildInput(buildInputBuilder.json);
      expect(buildInput.config.buildCodeAssets, isFalse);

      final buildErrors = await validateCodeAssetBuildInput(buildInput);
      expect(buildErrors, isEmpty);

      final buildOutputBuilder = BuildOutputBuilder();
      final buildOutputErrors = await validateCodeAssetBuildOutput(
        buildInput,
        buildOutputBuilder.build(),
      );
      expect(buildOutputErrors, isEmpty);

      final linkInputBuilder = makeLinkInputBuilder()
        ..setupLink(assets: [], recordedUsesFile: null, assetsFromLinking: []);
      final linkInput = LinkInput(linkInputBuilder.json);
      expect(linkInput.config.buildCodeAssets, isFalse);

      final linkErrors = await validateCodeAssetLinkInput(linkInput);
      expect(linkErrors, isEmpty);

      final linkOutputBuilder = LinkOutputBuilder();
      final linkOutputErrors = await validateCodeAssetLinkOutput(
        linkInput,
        linkOutputBuilder.build(),
      );
      expect(linkOutputErrors, isEmpty);

      final doctorInputBuilder = DoctorInputBuilder()
        ..setupDoctor(
          packageName: packageName,
          packageRoot: tempUri,
          outputFile: tempUri.resolve('output.json'),
        );
      final doctorInput = DoctorInput(doctorInputBuilder.json);
      expect(doctorInput.config.code, isNull);
      final doctorErrors = await validateCodeAssetDoctorInput(doctorInput);
      expect(doctorErrors, isEmpty);
    });

    test('DoctorInput.config.code validation', () async {
      final nonExistent = outDirUri.resolve('foo baz');
      final builder = DoctorInputBuilder()
        ..setupDoctor(
          packageName: packageName,
          packageRoot: tempUri,
          outputFile: tempUri.resolve('output.json'),
        )
        ..addExtension(
          DoctorCodeAssetExtension(
            configs: [
              DoctorCodeConfig(
                targetOS: OS.windows,
                targetArchitecture: Architecture.x64,
                cCompiler: CCompilerConfig(
                  compiler: nonExistent,
                  linker: nonExistent,
                  archiver: nonExistent,
                  windows: WindowsCCompilerConfig(
                    developerCommandPrompt: DeveloperCommandPrompt(
                      script: nonExistent,
                      arguments: [],
                    ),
                  ),
                ),
              ),
              DoctorCodeConfig(
                targetOS: OS.iOS,
                targetArchitecture: Architecture.arm64,
                iOS: DoctorIOSCodeConfig(targetSdk: IOSSdk.iPhoneOS),
              ),
            ],
          ),
        );
      final errors = await validateCodeAssetDoctorInput(
        DoctorInput(builder.json),
      );

      bool matches(String error, String field) => RegExp(
        r'DoctorInput\.config\.code\[0\]\.cCompiler\.'
        '$field (.*foo baz).* does not exist.',
      ).hasMatch(error);

      expect(errors.any((e) => matches(e, 'compiler')), true);
      expect(errors.any((e) => matches(e, 'linker')), true);
      expect(errors.any((e) => matches(e, 'archiver')), true);
      expect(
        errors.any((e) => matches(e, 'windows.developerCommandPrompt.script')),
        true,
      );

      traverseJson<Map<String, Object?>>(builder.json, [
        'config',
        'extensions',
        'code_assets',
        1,
      ]).remove('ios');
      expect(
        await validateCodeAssetDoctorInput(DoctorInput(builder.json)),
        contains(
          contains(
            "No value was provided for 'config.extensions.code_assets"
            ".1.ios'.",
          ),
        ),
      );

      // c_compiler present when c_compiler_status is provided_at_build fails
      // semantic validation.
      final mismatchedJson = DoctorInputBuilder()
        ..setupDoctor(
          packageName: packageName,
          packageRoot: tempUri,
          outputFile: tempUri.resolve('output.json'),
        )
        ..addExtension(
          DoctorCodeAssetExtension(
            configs: [
              DoctorCodeConfig(
                targetOS: OS.linux,
                targetArchitecture: Architecture.x64,
                cCompiler: CCompilerConfig(
                  compiler: nonExistent,
                  linker: nonExistent,
                  archiver: nonExistent,
                ),
              ),
            ],
          ),
        );
      traverseJson<Map<String, Object?>>(mismatchedJson.json, [
        'config',
        'extensions',
        'code_assets',
        0,
      ])['c_compiler_status'] = 'provided_at_build';
      expect(
        await validateCodeAssetDoctorInput(DoctorInput(mismatchedJson.json)),
        contains(
          'DoctorInput.config.code[0].cCompiler must be null when '
          'cCompilerStatus is provided_at_build.',
        ),
      );

      // c_compiler missing when c_compiler_status is provided fails syntax
      // validation.
      traverseJson<Map<String, Object?>>(mismatchedJson.json, [
          'config',
          'extensions',
          'code_assets',
          0,
        ])
        ..['c_compiler_status'] = 'provided'
        ..remove('c_compiler');
      expect(
        await validateCodeAssetDoctorInput(DoctorInput(mismatchedJson.json)),
        contains(
          contains(
            "No value was provided for 'config.extensions.code_assets"
            ".0.c_compiler'.",
          ),
        ),
      );

      // Unknown c_compiler_status values from newer SDKs pass validation and
      // fall back in the semantic API.
      final existingTool = File.fromUri(tempUri.resolve('fake_tool'))
        ..createSync();
      final unknownStatusInput = DoctorInput({
        'config': {
          'extensions': {
            'code_assets': [
              {
                'c_compiler_status': 'future_status',
                'target_architecture': 'x64',
                'target_os': 'linux',
              },
              {
                'c_compiler': {
                  'ar': existingTool.path,
                  'cc': existingTool.path,
                  'ld': existingTool.path,
                },
                'c_compiler_status': 'future_provided_status',
                'target_architecture': 'arm64',
                'target_os': 'macos',
              },
            ],
          },
        },
        'out_file': tempUri.resolve('output.json').toFilePath(),
        'package_name': 'my_package',
        'package_root': tempUri.toFilePath(),
      });
      expect(await validateCodeAssetDoctorInput(unknownStatusInput), isEmpty);
      expect(
        unknownStatusInput.config.code![0].cCompilerStatus,
        DoctorCCompilerStatus.notProvided,
      );
      expect(
        unknownStatusInput.config.code![1].cCompilerStatus,
        DoctorCCompilerStatus.provided,
      );

      // Empty code_assets list fails syntax validation instead of throwing.
      traverseJson<Map<String, Object?>>(mismatchedJson.json, [
        'config',
        'extensions',
      ])['code_assets'] = <Object?>[];
      expect(
        await validateCodeAssetDoctorInput(DoctorInput(mismatchedJson.json)),
        contains(
          contains(
            "Unexpected length 0 for 'config.extensions.code_assets'."
            ' Expected at least 1.',
          ),
        ),
      );
    });
  });
}

/// A minimal little-endian 64-bit ELF header for arm64 (`e_machine` 183).
///
/// Bundled dynamic libraries are checked against the target architecture, so
/// tests that exercise other validations write a header the check accepts.
Uint8List get _arm64ElfHeader {
  final bytes = Uint8List(64);
  bytes.setAll(0, const [0x7f, 0x45, 0x4c, 0x46]);
  bytes[4] = 2; // 64-bit.
  bytes[5] = 1; // Little-endian.
  ByteData.sublistView(bytes).setUint16(18, 183, Endian.little); // arm64.
  return bytes;
}
