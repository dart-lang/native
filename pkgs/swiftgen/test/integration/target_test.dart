// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

@TestOn('mac-os')
@Timeout(Duration(minutes: 5))
library;

import 'dart:io';

import 'package:ffigen/ffigen.dart' as fg;
import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:swiftgen/src/util.dart';
import 'package:swiftgen/swiftgen.dart';
import 'package:test/test.dart';

import 'util.dart';

void main() {
  test('Custom target is propagated to Swift2ObjCGenerator', () async {
    final [host, x64, arm] = await Future.wait([
      Target.host(),
      Target.macOSX64Latest(),
      Target.macOSArm64Latest(),
    ]);

    final hostArch = host.triple.split('-').first;

    Target compileTarget;

    // We will aim to generate bindings for a different architecture to ensure
    // that `Swift2ObjCGenerator` doesn't fallback to `host` architecture.
    if (x64.triple.startsWith(hostArch)) {
      compileTarget = arm;
    } else {
      compileTarget = x64;
    }

    final gen = TestGenerator('target');
    await gen.generateAndVerifyBindings(compileTarget);

    expect(
      File(gen.dylibFile).existsSync(),
      isTrue,
      reason: 'Dylib should be generated',
    );

    // Verify the architecture of the generated dylib
    final result = await Process.run('lipo', ['-info', gen.dylibFile]);

    // `lipo -info` outputs the architecture along with filename
    // hence we extract only the architecture rather than matching
    // on the entire output, because the filename can also contain
    // arm64 or x86_64.
    final compiledArch = result.stdout.toString().split(':').last;
    if (compileTarget.triple.startsWith('arm64')) {
      expect(
        compiledArch,
        equalsIgnoringWhitespace('arm64'),
        reason: 'Dylib should be compiled for arm64',
      );
    } else {
      expect(
        compiledArch,
        equalsIgnoringWhitespace('x86_64'),
        reason: 'Dylib should be compiled for x86_64',
      );
    }
  });

  test('iOS target is propagated to ffigen for iOS-only frameworks', () async {
    final tempDir = Directory.systemTemp.createTempSync('swiftgen_ios_target_');
    addTearDown(() => tempDir.deleteSync(recursive: true));

    final swiftFile = File(p.join(tempDir.path, 'ios_target.swift'))
      ..writeAsStringSync('''
import UIKit

@objc public class TestIOSView: UIView {
  @objc public static func makeInsets() -> UIEdgeInsets {
    return UIEdgeInsets(top: 1, left: 2, bottom: 3, right: 4)
  }
}
''');
    final helperSwiftFile = File(p.join(tempDir.path, 'ios_helper.swift'))
      ..writeAsStringSync('''
import UIKit

public class TestIOSHelper {
  public static func insetTop() -> Double {
    return Double(UIEdgeInsets(top: 1, left: 2, bottom: 3, right: 4).top)
  }
}
''');

    final wrapperFile = File(p.join(tempDir.path, 'ios_target_wrapper.swift'));
    final dartFile = File(p.join(tempDir.path, 'ios_target_bindings.dart'));
    final objcFile = File(p.join(tempDir.path, 'ios_target_bindings.m'));
    final dylibFile = File(p.join(tempDir.path, 'ios_target.dylib'));

    final severeLogs = <String>[];
    final logger = Logger.detached('ios_target_test')..level = Level.SEVERE;
    logger.onRecord.listen((record) => severeLogs.add(record.message));

    final iosTarget = await Target.iOSArm64Latest();
    await SwiftGenerator(
      target: iosTarget,
      inputs: [
        ObjCCompatibleSwiftFileInput(files: [swiftFile.uri]),
        SwiftFileInput(
          files: [helperSwiftFile.uri],
          tempModuleName: 'ios_helper',
        ),
      ],
      visitors: [
        Visitor(
          classDecl: (node) {
            if (node.name.startsWith('TestIOS')) {
              node.isIncluded = true;
            }
          },
        ),
      ],
      output: Output(
        swiftWrapperFile: SwiftWrapperFile(path: wrapperFile.uri),
        module: 'ios_target',
        dartFile: dartFile.uri,
        objectiveCFile: objcFile.uri,
      ),
      ffigen: FfiGeneratorOptions(
        visitors: [
          fg.Visitor(
            objCInterface: (node) {
              if (node.name.startsWith('TestIOS')) {
                node.isIncluded = true;
              }
            },
            enumClass: (node) => node.silenceWarning = true,
          ),
        ],
      ),
    ).generate(logger: logger, tempDirectory: tempDir.uri);

    expect(severeLogs, isEmpty);
    expect(dartFile.existsSync(), isTrue);

    final dartBindings = dartFile.readAsStringSync();
    expect(dartBindings, contains('extension type TestIOSView'));
    expect(dartBindings, contains('makeInsets'));
    expect(dartBindings, contains('UIEdgeInsets'));
    expect(dartBindings, contains('UIView'));
    expect(dartBindings, contains('extension type TestIOSHelperWrapper'));
    expect(dartBindings, contains('insetTop'));

    final sdkPath = p.absolute(iosTarget.sdk.toFilePath());
    final objSwift = p.join(tempDir.path, 'ios_target.o');
    final objHelper = p.join(tempDir.path, 'ios_helper.o');
    final objWrapper = p.join(tempDir.path, 'ios_target_wrapper.o');
    final objObjC = p.join(tempDir.path, 'ios_target_bindings_m.o');

    await run('swiftc', [
      '-c',
      swiftFile.path,
      helperSwiftFile.path,
      wrapperFile.path,
      '-module-name',
      'ios_target',
      '-target',
      iosTarget.triple,
      '-sdk',
      sdkPath,
    ], tempDir.path);

    expect(objcFile.existsSync(), isTrue);
    await run('clang', [
      '-x',
      'objective-c',
      '-fobjc-arc',
      '-fmodules',
      '-c',
      objcFile.path,
      '-fpic',
      '-target',
      iosTarget.triple,
      '-isysroot',
      sdkPath,
      '-o',
      objObjC,
    ], tempDir.path);

    await run('clang', [
      '-shared',
      '-framework',
      'Foundation',
      '-framework',
      'UIKit',
      '-target',
      iosTarget.triple,
      '-isysroot',
      sdkPath,
      objSwift,
      objHelper,
      objWrapper,
      objObjC,
      '-o',
      dylibFile.path,
    ], tempDir.path);

    expect(dylibFile.existsSync(), isTrue);
    final lipoResult = await Process.run('lipo', ['-info', dylibFile.path]);
    expect(lipoResult.exitCode, 0);
    expect(
      lipoResult.stdout.toString().split(':').last,
      equalsIgnoringWhitespace('arm64'),
    );
  });
}
