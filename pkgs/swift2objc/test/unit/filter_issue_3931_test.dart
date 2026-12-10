// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

@TestOn('mac-os')
library;

import 'dart:io';

import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:swift2objc/swift2objc.dart';
import 'package:test/test.dart';

import '../utils.dart';

void main() {
  group('Issue #3931 filtering tests', () {
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('swift2objc_3931_test_');
    });

    tearDown(() {
      tempDir.deleteSync(recursive: true);
    });

    Future<String> generate(
      String swiftSource, {
      required List<Visitor> visitors,
    }) async {
      final inputFile = File(p.join(tempDir.path, 'input.swift'))
        ..writeAsStringSync(swiftSource);
      final outputFile = File(p.join(tempDir.path, 'output.swift'));
      await Swift2ObjCGenerator(
        inputs: [
          FilesInputConfig(files: [inputFile.uri]),
        ],
        outputFile: outputFile.uri,
        tempDir: tempDir.uri,
        visitors: visitors,
      ).generate(logger: Logger.root);
      await expectValidSwift([inputFile.path, outputFile.path]);
      return outputFile.readAsStringSync();
    }

    test('Bullet 1: excluded members are omitted, do not leak deps, and skip '
        'unsupported transforms', () async {
      final output = await generate(
        '''
import Foundation

public class ExcludedMethodDep {}
public class ExcludedPropDep {}
public class ExcludedInitDep {}
public class ExcludedCaseDep {}

public struct GenericBox<T> {
  public var value: T
}

public class MainClass {
  public var keepProp: Int = 1
  public var dropProp: ExcludedPropDep { ExcludedPropDep() }
  public init(keep: Int) {}
  public init(drop: ExcludedInitDep) {}
  public func keepMe() -> Int { 1 }
  public func excludeMe() -> ExcludedMethodDep { ExcludedMethodDep() }
  public func unsupportedGeneric<T>(_ value: T) -> GenericBox<T> {
    GenericBox(value: value)
  }
}

public enum Choice {
  case keepCase
  case dropCase(ExcludedCaseDep)
}
''',
        visitors: [
          Visitor(
            swiftClass: (node) {
              if (node.originalName == 'MainClass') node.isIncluded = true;
            },
            enumClass: (node) {
              if (node.originalName == 'Choice') node.isIncluded = true;
            },
            method: (node) {
              if (node.originalName == 'excludeMe' ||
                  node.originalName == 'unsupportedGeneric') {
                node.isIncluded = false;
              }
            },
            property: (node) {
              if (node.originalName == 'dropProp') node.isIncluded = false;
            },
            initializer: (node) {
              if (node.params.any((p) => p.originalName == 'drop')) {
                node.isIncluded = false;
              }
            },
            enumCase: (node) {
              if (node.originalName == 'dropCase') node.isIncluded = false;
            },
          ),
        ],
      );

      expect(output, contains('class MainClassWrapper'));
      expect(output, contains('var keepProp'));
      expect(output, contains('init(keep:'));
      expect(output, contains('func keepMe'));
      expect(output, contains('class ChoiceWrapper'));
      expect(output, contains('var keepCase'));

      expect(output, isNot(contains('dropProp')));
      expect(output, isNot(contains('init(drop:')));
      expect(output, isNot(contains('excludeMe')));
      expect(output, isNot(contains('unsupportedGeneric')));
      expect(output, isNot(contains('dropCase')));

      expect(output, isNot(contains('ExcludedMethodDepWrapper')));
      expect(output, isNot(contains('ExcludedPropDepWrapper')));
      expect(output, isNot(contains('ExcludedInitDepWrapper')));
      expect(output, isNot(contains('ExcludedCaseDepWrapper')));
      expect(output, isNot(contains('GenericBox')));
    }, timeout: const Timeout(Duration(minutes: 5)));

    test(
      'Bullet 2a & 2b: extensions on excluded and stubbed types do not leak',
      () async {
        final output = await generate(
          '''
import Foundation

public class ExtDep {}

public class ExcludedClass {}
public extension ExcludedClass {
  func extOnExcluded() -> ExtDep { ExtDep() }
}

public class StubbedClass {}
public extension StubbedClass {
  func extOnStubbed() -> ExtDep { ExtDep() }
}

public class IncludedClass {
  public var ref: StubbedClass { StubbedClass() }
}
''',
          visitors: [
            Visitor(
              swiftClass: (node) {
                if (node.originalName == 'IncludedClass') {
                  node.isIncluded = true;
                }
              },
            ),
          ],
        );

        expect(output, contains('class IncludedClassWrapper'));
        expect(output, contains('class StubbedClassWrapper'));
        expect(output, isNot(contains('ExcludedClassWrapper')));
        expect(output, isNot(contains('extOnExcluded')));
        expect(output, isNot(contains('extOnStubbed')));
        expect(output, isNot(contains('extension StubbedClassWrapper')));
        expect(output, isNot(contains('ExtDepWrapper')));
      },
      timeout: const Timeout(Duration(minutes: 5)),
    );

    test(
      'Bullet 2c & 2d: includeExtensions toggle and extension member filtering',
      () async {
        const source = '''
import Foundation

public class ExtDep {}
public class DroppedExtDep {}

public class Target {
  public func base() -> Int { 1 }
}

public extension Target {
  func keptExt() -> ExtDep { ExtDep() }
  func droppedExt() -> DroppedExtDep { DroppedExtDep() }
}
''';

        // 2c: includeExtensions = false suppresses extension completely.
        final withoutExt = await generate(
          source,
          visitors: [
            Visitor(
              swiftClass: (node) {
                if (node.originalName == 'Target') {
                  node.isIncluded = true;
                  node.includeExtensions = false;
                }
              },
            ),
          ],
        );
        expect(withoutExt, contains('class TargetWrapper'));
        expect(withoutExt, isNot(contains('extension TargetWrapper')));
        expect(withoutExt, isNot(contains('keptExt')));
        expect(withoutExt, isNot(contains('ExtDepWrapper')));

        // 2d: default includeExtensions = true emits extension, while
        // excluding an individual extension method omits it and its deps.
        final withFilteredExt = await generate(
          source,
          visitors: [
            Visitor(
              swiftClass: (node) {
                if (node.originalName == 'Target') {
                  node.isIncluded = true;
                }
              },
              method: (node) {
                if (node.originalName == 'droppedExt') {
                  node.isIncluded = false;
                }
              },
            ),
          ],
        );
        expect(withFilteredExt, contains('extension TargetWrapper'));
        expect(withFilteredExt, contains('func keptExt'));
        expect(withFilteredExt, contains('class ExtDepWrapper'));
        expect(withFilteredExt, isNot(contains('droppedExt')));
        expect(withFilteredExt, isNot(contains('DroppedExtDepWrapper')));
      },
      timeout: const Timeout(Duration(minutes: 5)),
    );

    test(
      'Bullet 2e: explicitly included extension stubs its excluded target',
      () async {
        final output = await generate(
          '''
import Foundation

public class ExtDep {}

public class Target {
  public func baseMethod() -> Int { 1 }
}

public extension Target {
  func extMethod() -> ExtDep { ExtDep() }
}
''',
          visitors: [
            Visitor(
              extension: (node) {
                if (node.extendedType.originalName == 'Target') {
                  node.isIncluded = true;
                }
              },
            ),
          ],
        );

        expect(output, contains('// This wrapper is a stub.'));
        expect(output, contains('class TargetWrapper'));
        expect(output, isNot(contains('baseMethod')));
        expect(output, contains('extension TargetWrapper'));
        expect(output, contains('func extMethod'));
        expect(output, contains('class ExtDepWrapper'));
      },
      timeout: const Timeout(Duration(minutes: 5)),
    );

    test(
      'Bullet 3: stubbed enum does not leak cases, members, or transitive deps',
      () async {
        final output = await generate(
          '''
import Foundation

public class PayloadDep {}
public class HelperDep {}

public enum Status {
  case ok
  case payload(PayloadDep)
  public func helper() -> HelperDep { HelperDep() }
}

public class Holder {
  public var status: Status { .ok }
}
''',
          visitors: [
            Visitor(
              swiftClass: (node) {
                if (node.originalName == 'Holder') node.isIncluded = true;
              },
            ),
          ],
        );

        expect(output, contains('class HolderWrapper'));
        expect(output, contains('class StatusWrapper'));
        expect(output, contains('// This wrapper is a stub.'));
        expect(output, isNot(contains('var ok')));
        expect(output, isNot(contains('func payload')));
        expect(output, isNot(contains('func helper')));
        expect(output, isNot(contains('PayloadDepWrapper')));
        expect(output, isNot(contains('HelperDepWrapper')));
      },
      timeout: const Timeout(Duration(minutes: 5)),
    );
  });
}
