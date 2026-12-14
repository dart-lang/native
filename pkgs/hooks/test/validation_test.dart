// Copyright (c) 2024, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';

import 'package:hooks/hooks.dart';
import 'package:test/test.dart';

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

  BuildInput makeBuildInput() {
    final inputBuilder = BuildInputBuilder()
      ..setupShared(
        packageName: packageName,
        packageRoot: tempUri,
        outputFile: tempUri.resolve('output.json'),
        outputDirectoryShared: outDirSharedUri,
      )
      ..config.setupBuild(linkingEnabled: false);
    return inputBuilder.build();
  }

  test('linking not enabled', () async {
    final input = makeBuildInput();
    final outputBuilder = BuildOutputBuilder();
    final assetFile = File.fromUri(outDirUri.resolve('foo.dylib'));
    await assetFile.writeAsBytes([1, 2, 3]);
    outputBuilder.assets.addEncodedAsset(
      EncodedAsset('my-asset-type', {}),
      routing: const ToLinkHook('bar'),
    );
    final errors = await ProtocolBase.validateBuildOutput(
      input,
      outputBuilder.build(),
    );
    expect(errors, contains(contains('linkingEnabled is false')));
  });

  test('supported asset type', () async {
    final input = makeBuildInput();
    final outputBuilder = BuildOutputBuilder();
    final assetFile = File.fromUri(outDirUri.resolve('foo.dylib'));
    await assetFile.writeAsBytes([1, 2, 3]);
    outputBuilder.assets.addEncodedAsset(EncodedAsset('baz', {}));
    final errors = await ProtocolBase.validateBuildOutput(
      input,
      outputBuilder.build(),
    );
    expect(errors, contains(contains('"baz" is not a supported asset type')));
  });

  test('doctor input and output validation', () async {
    final inputBuilder = DoctorInputBuilder()
      ..setupDoctor(
        packageName: packageName,
        packageRoot: packageRootUri,
        outputFile: tempUri.resolve('doctor_output.json'),
      );
    final input = inputBuilder.build();
    expect(await ProtocolBase.validateDoctorInput(input), isEmpty);

    expect(
      await ProtocolBase.validateDoctorInput(DoctorInput({})),
      contains(contains('Syntax errors. Semantic validation skipped.')),
    );

    final invalidInput = DoctorInput({
      'config': <String, Object?>{},
      'package_name': packageName,
      'package_root': tempUri.resolve('non_existent_dir/').toFilePath(),
      'out_file': tempUri.resolve('doctor_output.json').toFilePath(),
    });
    expect(
      await ProtocolBase.validateDoctorInput(invalidInput),
      contains(contains('does not exist as a directory')),
    );

    final outputBuilder = DoctorOutputBuilder()
      ..addValidation(DoctorValidationResult(title: 'Test', type: .success));
    expect(
      await ProtocolBase.validateDoctorOutput(input, outputBuilder.build()),
      isEmpty,
    );

    final invalidOutput = DoctorOutput({
      'validations': [
        {'title': 'Missing type'},
      ],
    });
    expect(
      await ProtocolBase.validateDoctorOutput(input, invalidOutput),
      isNotEmpty,
    );
  });

  group('syntax errors are not duplicated for subclasses', () {
    test('overridden property on BuildInputSyntax.config', () async {
      final input = makeBuildInput();
      final invalidInputJson = Map<String, Object?>.of(input.json);
      invalidInputJson['config'] = <String, Object?>{
        'build_asset_types': <String>[],
        'linking_enabled': 'not_a_bool',
      };
      final errors = await ProtocolBase.validateBuildInput(
        BuildInput(invalidInputJson),
      );
      expect(errors.where((e) => e.contains('linking_enabled')), hasLength(1));
      expect(errors, hasLength(errors.toSet().length));
    });

    test('inherited if/then rule on BuildOutputSyntax', () async {
      final input = makeBuildInput();
      final invalidOutput = BuildOutput({
        'status': 'failure',
        'timestamp': DateTime.now().toIso8601String(),
      });
      final errors = await ProtocolBase.validateBuildOutput(
        input,
        invalidOutput,
      );
      expect(errors.where((e) => e.contains('failure_details')), hasLength(1));
      expect(errors, hasLength(errors.toSet().length));
    });

    test('overridden property on HooksMetadataAssetSyntax.encoding', () async {
      final input = makeBuildInput();
      final invalidOutput = BuildOutput({
        'assets': [
          {
            'type': 'hooks/metadata',
            'encoding': {'key': 123, 'value': 'v'},
          },
        ],
        'timestamp': DateTime.now().toIso8601String(),
      });
      final errors = await ProtocolBase.validateBuildOutput(
        input,
        invalidOutput,
      );
      expect(errors.where((e) => e.contains('key')), hasLength(1));
      expect(errors, hasLength(errors.toSet().length));
    });
  });
}
