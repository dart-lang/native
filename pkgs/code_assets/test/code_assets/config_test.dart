// Copyright (c) 2023, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

// ignore_for_file: experimental_member_use

import 'dart:io';

import 'package:code_assets/code_assets.dart';
import 'package:code_assets/src/code_assets/code_asset.dart';
import 'package:hooks/hooks.dart';
import 'package:test/test.dart';

import '../../../hooks/test/helpers.dart';

void main() async {
  late Uri outputDirectoryShared;
  late Uri outFile;
  late String packageName;
  late Uri packageRootUri;
  late Uri fakeClang;
  late Uri fakeLd;
  late Uri fakeAr;
  late List<EncodedAsset> assets;
  late Uri fakeVcVars;

  setUp(() async {
    final tempUri = Directory.systemTemp.uri;
    outFile = tempUri.resolve('output.json');
    outputDirectoryShared = tempUri.resolve('out_shared1/');
    packageName = 'my_package';
    packageRootUri = tempUri.resolve('$packageName/');
    fakeClang = tempUri.resolve('fake_clang');
    fakeLd = tempUri.resolve('fake_ld');
    fakeAr = tempUri.resolve('fake_ar');
    fakeVcVars = tempUri.resolve('vcvarsall.bat');

    assets = [
      CodeAsset(
        package: packageName,
        name: 'name',
        linkMode: DynamicLoadingBundled(),
        file: Uri.file('not there'),
      ).encode(),
    ];
  });

  // Full JSON to see where the config sits in the full JSON.
  // When removing the non-hierarchical JSON, we can change this test to only
  // check the nested key.
  Map<String, Object> inputJson({
    String hookType = 'build',
    OS targetOS = OS.android,
    String? sanitizer,
  }) {
    final codeConfig = {
      'target_architecture': 'arm64',
      'target_os': targetOS.name,
      'link_mode_preference': 'prefer_static',
      'c_compiler': {
        'ar': fakeAr.toFilePath(),
        'ld': fakeLd.toFilePath(),
        'cc': fakeClang.toFilePath(),
        'windows': {
          'developer_command_prompt': {
            'arguments': ['arg0', 'arg1'],
            'script': fakeVcVars.toFilePath(),
          },
        },
      },
      if (targetOS == OS.android) 'android': {'target_ndk_api': 30},
      if (targetOS == OS.macOS) 'macos': {'target_version': 13},
      if (targetOS == OS.iOS)
        'ios': {'target_sdk': 'iphoneos', 'target_version': 13},
      'sanitizer': ?sanitizer,
    };
    return {
      if (hookType == 'link')
        'assets': [
          {
            'type': 'code_assets/code',
            'encoding': {
              'file': 'not there',
              'id': 'package:my_package/name',
              'link_mode': {'type': 'dynamic_loading_bundle'},
            },
          },
        ],
      if (hookType == 'link')
        'assets_from_linking': [
          {
            'type': 'code_assets/code',
            'encoding': {
              'file': 'not there',
              'id': 'package:my_package/name2',
              'link_mode': {'type': 'dynamic_loading_bundle'},
            },
          },
        ],
      'config': {
        'build_asset_types': ['code_assets/code'],
        'extensions': {'code_assets': codeConfig},
        if (hookType == 'build') 'linking_enabled': false,
      },
      'out_dir_shared': outputDirectoryShared.toFilePath(),
      'out_file': outFile.toFilePath(),
      'package_name': packageName,
      'package_root': packageRootUri.toFilePath(),
    };
  }

  // Full JSON to see where the config sits in the full JSON.
  // When removing the non-hierarchical JSON, we can change this test to only
  // check the nested key.
  Map<String, Object> linkOutputJson() => {
    'assets': [
      {'some_key': 'some_value', 'type': 'some_asset_type'},
      {'some_other_key': 'some_value', 'type': 'some_other_asset_type'},
    ],
    'assets_for_linking': {
      'package_with_linker': [
        {
          'encoding': {'key': 'foo', 'value': 'bar'},
          'type': 'hooks/metadata',
        },
      ],
    },
    'dependencies': ['/assets/data_2.json', '/assets/data_3.json'],
    'status': 'success',
    'timestamp': '2025-02-11 11:20:20.000',
  };

  void expectCorrectCodeConfig(
    CodeConfig codeCondig, {
    OS targetOS = OS.android,
    Sanitizer? sanitizer,
  }) {
    expect(codeCondig.targetArchitecture, Architecture.arm64);
    if (targetOS == OS.android) {
      expect(codeCondig.android.targetNdkApi, 30);
    }
    if (targetOS == OS.macOS) {
      expect(codeCondig.macOS.deploymentVersion, AppleVersion(13));
    }
    if (targetOS == OS.iOS) {
      expect(codeCondig.iOS.deploymentVersion, AppleVersion(13));
      expect(codeCondig.iOS.targetSdk, IOSSdk.iPhoneOS);
    }
    expect(codeCondig.linkModePreference, LinkModePreference.preferStatic);
    expect(codeCondig.cCompiler?.compiler, fakeClang);
    expect(codeCondig.cCompiler?.linker, fakeLd);
    expect(codeCondig.cCompiler?.archiver, fakeAr);
    expect(codeCondig.sanitizer, sanitizer);
  }

  test('BuildInput.config.code', () {
    final inputBuilder = BuildInputBuilder()
      ..setupShared(
        packageName: packageName,
        packageRoot: packageRootUri,
        outputFile: outFile,
        outputDirectoryShared: outputDirectoryShared,
      )
      ..config.setupBuild(linkingEnabled: false)
      ..addExtension(
        CodeAssetExtension(
          targetOS: OS.android,
          targetArchitecture: Architecture.arm64,
          android: AndroidCodeConfig(targetNdkApi: 30),
          linkModePreference: LinkModePreference.preferStatic,
          cCompiler: CCompilerConfig(
            compiler: fakeClang,
            linker: fakeLd,
            archiver: fakeAr,
            windows: WindowsCCompilerConfig(
              developerCommandPrompt: DeveloperCommandPrompt(
                script: fakeVcVars,
                arguments: ['arg0', 'arg1'],
              ),
            ),
          ),
        ),
      );
    final input = inputBuilder.build();
    expect(input.json, inputJson());
    expectCorrectCodeConfig(input.config.code);
  });

  test('BuildInput.config.code throws StateError when buildCodeAssets is '
      'false', () {
    final inputBuilder = BuildInputBuilder()
      ..setupShared(
        packageName: packageName,
        packageRoot: packageRootUri,
        outputFile: outFile,
        outputDirectoryShared: outputDirectoryShared,
      )
      ..config.setupBuild(linkingEnabled: false);
    final input = inputBuilder.build();
    expect(input.config.buildCodeAssets, isFalse);
    expect(() => input.config.code, throwsStateError);
  });

  test('LinkInput.config.code throws StateError when buildCodeAssets is '
      'false', () {
    final inputBuilder = LinkInputBuilder()
      ..setupShared(
        packageName: packageName,
        packageRoot: packageRootUri,
        outputFile: outFile,
        outputDirectoryShared: outputDirectoryShared,
      )
      ..setupLink(
        assets: assets,
        recordedUsesFile: null,
        assetsFromLinking: [],
      );
    final input = inputBuilder.build();
    expect(input.config.buildCodeAssets, isFalse);
    expect(() => input.config.code, throwsStateError);
  });

  test('BuildInput from json ', () {
    for (final targetOS in [OS.android, OS.iOS, OS.macOS]) {
      final input = BuildInput(inputJson(targetOS: targetOS));
      expect(input.packageName, packageName);
      expect(input.packageRoot, packageRootUri);
      expect(input.outputDirectoryShared, outputDirectoryShared);
      expect(input.config.linkingEnabled, false);
      expect(input.config.buildAssetTypes, [CodeAssetType.type]);
      expectCorrectCodeConfig(input.config.code, targetOS: targetOS);
    }
  });

  test('BuildInput with sanitizer', () {
    final inputBuilder = BuildInputBuilder()
      ..setupShared(
        packageName: packageName,
        packageRoot: packageRootUri,
        outputFile: outFile,
        outputDirectoryShared: outputDirectoryShared,
      )
      ..config.setupBuild(linkingEnabled: false)
      ..addExtension(
        CodeAssetExtension(
          targetOS: OS.android,
          targetArchitecture: Architecture.arm64,
          android: AndroidCodeConfig(targetNdkApi: 30),
          linkModePreference: LinkModePreference.preferStatic,
          sanitizer: Sanitizer.asan,
          cCompiler: CCompilerConfig(
            compiler: fakeClang,
            linker: fakeLd,
            archiver: fakeAr,
            windows: WindowsCCompilerConfig(
              developerCommandPrompt: DeveloperCommandPrompt(
                script: fakeVcVars,
                arguments: ['arg0', 'arg1'],
              ),
            ),
          ),
        ),
      );
    final input = inputBuilder.build();
    expect(input.json, inputJson(sanitizer: 'asan'));
    expectCorrectCodeConfig(input.config.code, sanitizer: Sanitizer.asan);
  });

  test('BuildInput with custom sanitizer', () {
    final input = BuildInput(inputJson(sanitizer: 'custom_sanitizer'));
    expect(input.config.code.sanitizer?.name, 'custom_sanitizer');
  });

  test('LinkInput.{code,codeAssets}', () {
    final inputBuilder = LinkInputBuilder()
      ..setupShared(
        packageName: packageName,
        packageRoot: packageRootUri,
        outputFile: outFile,
        outputDirectoryShared: outputDirectoryShared,
      )
      ..setupLink(
        assets: assets,
        recordedUsesFile: null,
        assetsFromLinking: [
          CodeAsset(
            name: 'name2',
            package: 'my_package',
            file: Uri.file('not there'),
            linkMode: DynamicLoadingBundled(),
          ).encode(),
        ],
      )
      ..addExtension(
        CodeAssetExtension(
          targetOS: OS.android,
          targetArchitecture: Architecture.arm64,
          android: AndroidCodeConfig(targetNdkApi: 30),
          linkModePreference: LinkModePreference.preferStatic,
          cCompiler: CCompilerConfig(
            compiler: fakeClang,
            linker: fakeLd,
            archiver: fakeAr,
            windows: WindowsCCompilerConfig(
              developerCommandPrompt: DeveloperCommandPrompt(
                script: fakeVcVars,
                arguments: ['arg0', 'arg1'],
              ),
            ),
          ),
        ),
      );
    final input = inputBuilder.build();
    expect(input.json, inputJson(hookType: 'link'));
    expectCorrectCodeConfig(input.config.code);
    expect(input.assets.encodedAssets, assets);
  });

  test('LinkInput from json', () {
    for (final targetOS in [OS.android, OS.iOS, OS.macOS]) {
      final input = LinkInput(inputJson(targetOS: targetOS, hookType: 'link'));
      expect(input.packageName, packageName);
      expect(input.packageRoot, packageRootUri);
      expect(input.outputDirectoryShared, outputDirectoryShared);
      expect(input.config.buildAssetTypes, [CodeAssetType.type]);
      expectCorrectCodeConfig(input.config.code, targetOS: targetOS);
    }
  });

  test('BuildInput.config.code: custom architecture', () {
    final input = inputJson();
    traverseJson<Map<String, Object?>>(input, [
      'config',
      'extensions',
      'code_assets',
    ])['target_architecture'] = 'mips';
    expect(BuildInput(input).config.code.targetArchitecture.name, 'mips');
  });

  test('LinkInput.config.code: custom os', () {
    final input = inputJson(hookType: 'link');
    traverseJson<Map<String, Object?>>(input, [
      'config',
      'extensions',
      'code_assets',
    ])['target_os'] = 'ohos';
    expect(LinkInput(input).config.code.targetOS.name, 'ohos');
  });

  test('LinkInput.config.code.target_os invalid type', () {
    final input = inputJson(hookType: 'link');
    traverseJson<Map<String, Object?>>(input, [
      'config',
      'extensions',
      'code_assets',
    ])['target_os'] = 123;
    expect(
      () => LinkInput(input).config.code.targetOS,
      throwsA(
        predicate(
          (e) =>
              e is FormatException &&
              e.message.contains(
                "Unexpected value '123' (int) for "
                "'config.extensions.code_assets.target_os'. "
                'Expected a String.',
              ),
        ),
      ),
    );
  });

  test('LinkInput.config.code.link_mode_preference missing', () {
    final input = inputJson(hookType: 'link');
    traverseJson<Map<String, Object?>>(input, [
      'config',
      'extensions',
      'code_assets',
    ]).remove('link_mode_preference');
    expect(
      () => LinkInput(input).config.code.linkModePreference,
      throwsA(
        predicate(
          (e) =>
              e is FormatException &&
              e.message.contains(
                'No value was provided for '
                "'config.extensions.code_assets.link_mode_preference'.",
              ),
        ),
      ),
    );
  });

  test('LinkInput.assets.0.link_mode missing', () {
    final input = inputJson(hookType: 'link');
    traverseJson<Map<String, Object?>>(input, [
      'assets',
      0,
      'encoding',
    ]).remove('link_mode');
    expect(
      () => LinkInput(input).assets.code.first.linkMode,
      throwsA(
        predicate(
          (e) =>
              e is FormatException &&
              e.message.contains("""
No value was provided for 'assets.0.encoding.link_mode'."""),
        ),
      ),
    );
  });

  test('LinkInput.assets_from_linking.0.encoding.link_mode missing', () {
    final input = inputJson(hookType: 'link');
    traverseJson<Map<String, Object?>>(input, [
      'assets_from_linking',
      0,
      'encoding',
    ]).remove('link_mode');
    expect(
      () =>
          LinkInput(input).assets.assetsFromLinking.first.asCodeAsset.linkMode,
      throwsA(
        predicate(
          (e) =>
              e is FormatException &&
              e.message.contains("""
No value was provided for 'assets_from_linking.0.encoding.link_mode'."""),
        ),
      ),
    );
  });

  test('LinkOutput.assets_for_linking.package_with_linker.0.type missing', () {
    final input = linkOutputJson();
    traverseJson<Map<String, Object?>>(input, [
      'assets_for_linking',
      'package_with_linker',
      0,
    ]).remove('type');
    expect(
      () =>
          LinkOutput(input).assets.encodedAssetsForLink.values.first.first.type,
      throwsA(
        predicate(
          (e) =>
              e is FormatException &&
              e.message.contains(
                "No value was provided for 'package_with_linker.0.type'.",
              ),
        ),
      ),
    );
  });

  test('DoctorInput.config.code with DoctorCodeAssetExtension', () {
    final inputBuilder = DoctorInputBuilder()
      ..setupDoctor(
        packageName: packageName,
        packageRoot: packageRootUri,
        outputFile: outFile,
      )
      ..addExtension(
        DoctorCodeAssetExtension(
          configs: [
            DoctorCodeConfig(
              targetOS: OS.macOS,
              targetArchitecture: Architecture.arm64,
              cCompiler: CCompilerConfig(
                compiler: fakeClang,
                linker: fakeLd,
                archiver: fakeAr,
              ),
            ),
            DoctorCodeConfig(
              targetOS: OS.iOS,
              targetArchitecture: Architecture.arm64,
              iOS: DoctorIOSCodeConfig(targetSdk: IOSSdk.iPhoneOS),
            ),
            DoctorCodeConfig(
              targetOS: OS.linux,
              targetArchitecture: Architecture.x64,
              cCompilerStatus: DoctorCCompilerStatus.providedAtBuild,
            ),
          ],
        ),
      );
    final input = inputBuilder.build();
    final configs = input.config.code!;
    expect(configs, hasLength(3));
    expect(configs[0], isA<CodeConfigBase>());
    expect(configs[0].targetOS, OS.macOS);
    expect(configs[0].targetArchitecture, Architecture.arm64);
    expect(configs[0].cCompiler?.compiler, fakeClang);
    expect(configs[0].cCompilerStatus, DoctorCCompilerStatus.provided);
    expect(configs[1].targetOS, OS.iOS);
    expect(configs[1].targetArchitecture, Architecture.arm64);
    expect(configs[1].cCompiler, isNull);
    expect(configs[1].cCompilerStatus, DoctorCCompilerStatus.notProvided);
    expect(configs[1].iOS, isA<IOSCodeConfigBase>());
    expect(configs[1].iOS.targetSdk, IOSSdk.iPhoneOS);
    expect(configs[2].targetOS, OS.linux);
    expect(configs[2].targetArchitecture, Architecture.x64);
    expect(configs[2].cCompiler, isNull);
    expect(configs[2].cCompilerStatus, DoctorCCompilerStatus.providedAtBuild);
    expect(
      DoctorCCompilerStatus.providedAtBuild.toString(),
      'provided_at_build',
    );
    expect(
      DoctorCCompilerStatus.fromString('future_status'),
      DoctorCCompilerStatus.notProvided,
    );
    expect(
      DoctorCCompilerStatus.fromString('future_status').hashCode,
      DoctorCCompilerStatus.notProvided.hashCode,
    );

    final futureStatusInput = DoctorInput({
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
                'ar': fakeAr.toFilePath(),
                'cc': fakeClang.toFilePath(),
                'ld': fakeLd.toFilePath(),
              },
              'c_compiler_status': 'future_provided_status',
              'target_architecture': 'arm64',
              'target_os': 'macos',
            },
          ],
        },
      },
      'out_file': outFile.toFilePath(),
      'package_name': packageName,
      'package_root': packageRootUri.toFilePath(),
    });
    final futureConfigs = futureStatusInput.config.code!;
    expect(futureConfigs, hasLength(2));
    expect(futureConfigs[0].cCompilerStatus, DoctorCCompilerStatus.notProvided);
    expect(futureConfigs[0].cCompiler, isNull);
    expect(futureConfigs[1].cCompilerStatus, DoctorCCompilerStatus.provided);
    expect(futureConfigs[1].cCompiler?.compiler, fakeClang);
    expect(
      () => DoctorCodeConfig(
        targetOS: OS.linux,
        targetArchitecture: Architecture.x64,
        cCompilerStatus: DoctorCCompilerStatus.provided,
      ),
      throwsArgumentError,
    );
    expect(
      () => DoctorCodeConfig(
        targetOS: OS.linux,
        targetArchitecture: Architecture.x64,
        cCompiler: CCompilerConfig(
          compiler: fakeClang,
          linker: fakeLd,
          archiver: fakeAr,
        ),
        cCompilerStatus: DoctorCCompilerStatus.providedAtBuild,
      ),
      throwsArgumentError,
    );

    final buildInputBuilder = BuildInputBuilder()
      ..setupShared(
        packageName: packageName,
        packageRoot: packageRootUri,
        outputFile: outFile,
        outputDirectoryShared: outputDirectoryShared,
      )
      ..config.setupBuild(linkingEnabled: false)
      ..addExtension(
        CodeAssetExtension(
          targetOS: OS.iOS,
          targetArchitecture: Architecture.arm64,
          linkModePreference: LinkModePreference.dynamic,
          iOS: IOSCodeConfig(
            targetSdk: IOSSdk.iPhoneOS,
            deploymentVersion: AppleVersion(16),
          ),
        ),
      );
    final buildCodeConfig = buildInputBuilder.build().config.code;
    expect(buildCodeConfig, isA<CodeConfigBase>());
    expect(buildCodeConfig, isNot(isA<DoctorCodeConfig>()));
    expect(buildCodeConfig.iOS, isA<IOSCodeConfigBase>());
    expect(buildCodeConfig.iOS, isNot(isA<DoctorIOSCodeConfig>()));
  });

  test('DoctorInput.config.code is null when not configured', () {
    final inputBuilder = DoctorInputBuilder()
      ..setupDoctor(
        packageName: packageName,
        packageRoot: packageRootUri,
        outputFile: outFile,
      );
    final input = inputBuilder.build();
    expect(input.config.code, isNull);
  });

  test('DoctorCodeAssetExtension rejects empty configs', () {
    expect(() => DoctorCodeAssetExtension(configs: []), throwsArgumentError);
  });
}
