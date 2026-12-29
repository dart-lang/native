// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

@TestOn('mac-os')
@Timeout(Duration(minutes: 5))
library;

import 'dart:io';

import 'package:ffigen/ffigen.dart' as fg;
import 'package:path/path.dart' as p;
import 'package:swiftgen/src/util.dart';
import 'package:swiftgen/swiftgen.dart';
import 'package:test/test.dart';

import 'util.dart';

// The closure makes ffigen emit block trampolines, and so a .m file.
const _greeter = '''
import Foundation

@objc public class TestGreeter: NSObject {
  @objc public static func greet(completion: @escaping (String) -> Void) {
    completion("Hello")
  }
}
''';

void main() {
  late Directory root;
  late Directory systemTemp;
  late File objcFile;
  late File defaultHeader;

  setUp(() {
    root = Directory.systemTemp.createTempSync('swiftgen_objc_header_');
    systemTemp = Directory(p.join(root.path, 'system_temp'))..createSync();
    objcFile = File(p.join(root.path, 'out', 'greeter.m'));
    defaultHeader = File(p.join(root.path, 'out', 'greeter_mod.h'));
  });
  tearDown(() => root.deleteSync(recursive: true));

  Future<void> generate(String swift, {Uri? header, Uri? tempDirectory}) async {
    final swiftFile = File(p.join(root.path, 'greeter.swift'))
      ..writeAsStringSync(swift);
    final generator = SwiftGenerator(
      target: await hostTarget,
      inputs: [
        ObjCCompatibleSwiftFileInput(files: [swiftFile.uri]),
      ],
      output: Output(
        module: 'greeter_mod',
        dartFile: Uri.file(p.join(root.path, 'out', 'greeter.dart')),
        objectiveCFile: objcFile.uri,
        objectiveCHeaderFile: header,
      ),
      ffigen: FfiGeneratorOptions(
        visitors: [
          fg.Visitor(
            objCInterface: (node) {
              if (node.name == 'TestGreeter') node.isIncluded = true;
            },
          ),
        ],
      ),
    );
    await IOOverrides.runZoned(
      () => generator.generate(logger: null, tempDirectory: tempDirectory),
      getSystemTempDirectory: () => systemTemp,
    );
  }

  Iterable<String> localImports() => RegExp(
    r'^#import "(.*)"$',
    multiLine: true,
  ).allMatches(objcFile.readAsStringSync()).map((match) => match.group(1)!);

  Future<void> compile(String objcPath) async {
    final target = await hostTarget;
    await run('clang', [
      '-x',
      'objective-c',
      '-fobjc-arc',
      '-fmodules',
      '-c',
      objcPath,
      '-fpic',
      '-target',
      target.triple,
      '-isysroot',
      p.absolute(target.sdk.toFilePath()),
      '-o',
      p.join(root.path, 'greeter.o'),
    ], root.path);
  }

  test('Header is written beside the .m file by default', () async {
    await generate(_greeter);

    expect(localImports(), ['greeter_mod.h']);
    expect(defaultHeader.existsSync(), isTrue);
    expect(systemTemp.listSync(), isEmpty);

    final moved = objcFile.parent.renameSync(p.join(root.path, 'moved'));
    await compile(p.join(moved.path, 'greeter.m'));
  });

  test('Custom header path and temp directory', () async {
    final header = File(p.join(root.path, 'include', 'nested', 'custom.h'));
    final tempDir = Directory(p.join(root.path, 'caller_temp'))..createSync();
    await generate(
      _greeter,
      header: header.uri,
      tempDirectory: Uri.directory(tempDir.path),
    );

    expect(localImports(), ['../include/nested/custom.h']);
    expect(objcFile.readAsStringSync(), isNot(contains('caller_temp')));
    expect(header.existsSync(), isTrue);
    expect(tempDir.existsSync(), isTrue);
    await compile(objcFile.path);
  });

  test('Temp directory is deleted when swiftc fails', () async {
    await expectLater(
      generate('this is not Swift'),
      throwsA(isA<ProcessException>()),
    );
    expect(systemTemp.listSync(), isEmpty);
  });

  test('No header is left behind when no .m file is needed', () async {
    await generate('''
import Foundation

@objc public class TestGreeter: NSObject {
  @objc public func ping() -> Int { 1 }
}
''');

    expect(objcFile.existsSync(), isFalse);
    expect(defaultHeader.existsSync(), isFalse);
    expect(systemTemp.listSync(), isEmpty);
  });
}
