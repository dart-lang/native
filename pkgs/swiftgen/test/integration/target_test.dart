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
              if (node.name == 'TestIOSView' || node.name == 'UIView') {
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
    expect(dartBindings, contains('"ios_target.TestIOSView"'));
    expect(dartBindings, contains('makeInsets'));
    expect(dartBindings, contains('UIEdgeInsets'));
    expect(dartBindings, contains('extension type UIView'));
    expect(dartBindings, contains('"UIView"'));
    expect(dartBindings, isNot(contains('ios_target.UIView')));
    expect(dartBindings, contains('extension type TestIOSHelperWrapper'));
    expect(dartBindings, contains('"ios_target.TestIOSHelperWrapper"'));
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

  test('Auto-bridges swift2objc outputs when ffigen is omitted', () async {
    final tempDir = Directory.systemTemp.createTempSync('swiftgen_autobridge_');
    addTearDown(() => tempDir.deleteSync(recursive: true));

    final swiftFile = File(p.join(tempDir.path, 'bridge.swift'))
      ..writeAsStringSync('''
import Foundation

public class StubDep {
  public var value: Int = 1
}

public class UnreferencedClass {
  public var secret: Int = 2
}

public class IncludedClass {
  public static func makeDep() -> StubDep {
    return StubDep()
  }
}
''');

    final wrapperFile = File(p.join(tempDir.path, 'bridge_wrapper.swift'));
    final dartFile = File(p.join(tempDir.path, 'bridge_bindings.dart'));
    final objcFile = File(p.join(tempDir.path, 'bridge_bindings.m'));

    await SwiftGenerator(
      target: await Target.host(),
      inputs: [
        SwiftFileInput(files: [swiftFile.uri], tempModuleName: 'bridge_mod'),
      ],
      visitors: [
        Visitor(
          classDecl: (node) {
            if (node.name == 'IncludedClass') {
              node.isIncluded = true;
            }
          },
        ),
      ],
      output: Output(
        swiftWrapperFile: SwiftWrapperFile(path: wrapperFile.uri),
        module: 'bridge_mod',
        dartFile: dartFile.uri,
        objectiveCFile: objcFile.uri,
      ),
    ).generate(logger: null, tempDirectory: tempDir.uri);

    expect(dartFile.existsSync(), isTrue);

    final dartBindings = dartFile.readAsStringSync();
    expect(dartBindings, contains('extension type IncludedClassWrapper'));
    expect(dartBindings, contains('"bridge_mod.IncludedClassWrapper"'));
    expect(dartBindings, contains('makeDep'));
    expect(dartBindings, contains('WARNING: StubDepWrapper is a stub.'));
    expect(dartBindings, contains('extension type StubDepWrapper'));
    expect(dartBindings, isNot(contains('UnreferencedClass')));
  });

  test(
    'ObjCCompatibleSwiftFileInput without ffigen visitors logs severe error',
    () async {
      final tempDir = Directory.systemTemp.createTempSync(
        'swiftgen_empty_objc_compat_',
      );
      addTearDown(() => tempDir.deleteSync(recursive: true));

      final swiftFile = File(p.join(tempDir.path, 'compat.swift'))
        ..writeAsStringSync('''
import Foundation

@objc public class CompatClass: NSObject {
  @objc public func ping() -> Int { 1 }
}
''');

      final dartFile = File(p.join(tempDir.path, 'compat_bindings.dart'));
      final objcFile = File(p.join(tempDir.path, 'compat_bindings.m'));

      final severeLogs = <String>[];
      final logger = Logger.detached('empty_objc_compat_test')
        ..level = Level.ALL;
      logger.onRecord.listen((record) {
        if (record.level == Level.SEVERE) {
          severeLogs.add(record.message);
        }
      });

      await SwiftGenerator(
        target: await Target.host(),
        inputs: [
          ObjCCompatibleSwiftFileInput(files: [swiftFile.uri]),
        ],
        output: Output(
          module: 'compat_mod',
          dartFile: dartFile.uri,
          objectiveCFile: objcFile.uri,
        ),
      ).generate(logger: logger, tempDirectory: tempDir.uri);

      expect(severeLogs, contains(contains('No visitors were provided')));
    },
  );

  test(
    'ffigen.visitors see default output.module and can clear or override it',
    () async {
      final tempDir = Directory.systemTemp.createTempSync(
        'swiftgen_module_override_',
      );
      addTearDown(() => tempDir.deleteSync(recursive: true));

      final swiftFile = File(p.join(tempDir.path, 'mod_override.swift'))
        ..writeAsStringSync('''
import Foundation

@objc public class ClearedModuleClass: NSObject {
  @objc public func ping() -> Int { 1 }
}

@objc public class CustomModuleClass: NSObject {
  @objc public func ping() -> Int { 2 }
}
''');

      final dartFile = File(p.join(tempDir.path, 'mod_override_bindings.dart'));
      final objcFile = File(p.join(tempDir.path, 'mod_override_bindings.m'));

      final seenModules = <String, String?>{};

      await SwiftGenerator(
        target: await Target.host(),
        inputs: [
          ObjCCompatibleSwiftFileInput(files: [swiftFile.uri]),
        ],
        output: Output(
          module: 'default_mod',
          dartFile: dartFile.uri,
          objectiveCFile: objcFile.uri,
        ),
        ffigen: FfiGeneratorOptions(
          visitors: [
            fg.Visitor(
              objCInterface: (node) {
                if (node.originalName == 'ClearedModuleClass') {
                  seenModules[node.originalName] = node.module;
                  node.isIncluded = true;
                  node.module = null;
                } else if (node.originalName == 'CustomModuleClass') {
                  seenModules[node.originalName] = node.module;
                  node.isIncluded = true;
                  node.module = 'CustomModule';
                }
              },
            ),
          ],
        ),
      ).generate(logger: null, tempDirectory: tempDir.uri);

      expect(seenModules, {
        'ClearedModuleClass': 'default_mod',
        'CustomModuleClass': 'default_mod',
      });

      final dartBindings = dartFile.readAsStringSync();
      expect(dartBindings, contains('"ClearedModuleClass"'));
      expect(dartBindings, isNot(contains('"default_mod.ClearedModuleClass"')));
      expect(dartBindings, contains('"CustomModule.CustomModuleClass"'));
      expect(dartBindings, isNot(contains('"default_mod.CustomModuleClass"')));
    },
  );

  test('Auto-bridges generated SWIFT_EXTENSION categories on stubbed and '
      'included classes', () async {
    final tempRoot = Directory(p.join(pkgDir, 'test/integration/temp'))
      ..createSync(recursive: true);
    final tempDir = tempRoot.createTempSync('swiftgen_extension_autobridge_');
    addTearDown(() => tempDir.deleteSync(recursive: true));

    final swiftFile = File(p.join(tempDir.path, 'ext.swift'))
      ..writeAsStringSync('''
import Foundation

public class StubbedHost {
  public var value: Int
  public init(value: Int) {
    self.value = value
  }
}

public extension StubbedHost {
  func extInstanceMethod() -> Int {
    return value + 1
  }

  static func extStaticMethod() -> Int {
    return 42
  }
}

public struct IncludedHost {
  public var value: Int
  public init(value: Int) {
    self.value = value
  }
}

public extension IncludedHost {
  init(doubled: Int) {
    self.init(value: doubled * 2)
  }

  func extHelper() -> Int {
    return value + 10
  }
}
''');

    final wrapperFile = File(p.join(tempDir.path, 'ext_wrapper.swift'));
    final dartFile = File(p.join(tempDir.path, 'ext_bindings.dart'));
    final objcFile = File(p.join(tempDir.path, 'ext_bindings.m'));

    await SwiftGenerator(
      target: await Target.host(),
      inputs: [
        SwiftFileInput(files: [swiftFile.uri], tempModuleName: 'ext_mod'),
      ],
      visitors: [
        Visitor(
          struct: (node) {
            if (node.name == 'IncludedHost') {
              node.isIncluded = true;
            }
          },
          extension: (node) {
            node.isIncluded = true;
          },
        ),
      ],
      output: Output(
        swiftWrapperFile: SwiftWrapperFile(path: wrapperFile.uri),
        module: 'ext_mod',
        dartFile: dartFile.uri,
        objectiveCFile: objcFile.uri,
      ),
    ).generate(logger: null, tempDirectory: tempDir.uri);

    expect(dartFile.existsSync(), isTrue);

    final dartBindings = dartFile.readAsStringSync();
    // StubbedHost is stubbed, but its extension's instance & static methods
    // are included and the class object for StubbedHostWrapper is declared.
    expect(dartBindings, contains('WARNING: StubbedHostWrapper is a stub.'));
    expect(dartBindings, contains('extInstanceMethod'));
    expect(dartBindings, contains('extStaticMethod'));
    expect(dartBindings, contains('final _class_StubbedHostWrapper ='));

    // IncludedHost has its extension's convenience init (instancetype) and
    // instance method included.
    expect(dartBindings, contains('extension type IncludedHostWrapper'));
    expect(dartBindings, contains('initWithDoubled'));
    expect(dartBindings, contains('extHelper'));

    // Verify the generated Dart bindings analyze cleanly (no undeclared
    // _class_ identifiers or type errors).
    final analyzeResult = await Process.run(Platform.resolvedExecutable, [
      'analyze',
      dartFile.path,
    ], workingDirectory: pkgDir);
    expect(
      analyzeResult.exitCode,
      0,
      reason:
          'dart analyze failed:\n${analyzeResult.stdout}\n'
          '${analyzeResult.stderr}',
    );
  });
}
