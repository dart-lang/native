// Copyright (c) 2024, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

@TestOn('mac-os')
library;

import 'dart:io';

import 'package:args/args.dart';
import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:swift2objc/swift2objc.dart';
import 'package:test/test.dart';

import '../utils.dart';

void main([List<String>? args]) {
  final regen = args == null
      ? false
      : (ArgParser()..addFlag('regen')).parse(args).flag('regen');

  group('Unit test for filter', () {
    final thisDir = p.join(testDir, 'unit');
    final tempDir = p.join(thisDir, 'temp');
    final inputFile = p.join(thisDir, 'filter_test_input.swift');

    void filterTest(
      String name,
      String expectedOutputFile,
      List<Visitor> visitors, {
      required Set<String> expectedIncluded,
    }) {
      test(name, () async {
        final output = p.join(thisDir, expectedOutputFile);
        final actualOutputFile = p.join(
          tempDir,
          '${p.basenameWithoutExtension(output)}.g.swift',
        );

        final result = await Swift2ObjCGenerator(
          inputs: [
            FilesInputConfig(files: [Uri.file(inputFile)]),
          ],
          outputFile: Uri.file(actualOutputFile),
          tempDir: Directory(tempDir).uri,
          preamble: '// Test preamble text',
          visitors: visitors,
        ).generate(logger: Logger.root);

        expect(result.includedInterfaces, expectedIncluded);
        expect(result.includedExtensionTargets, isEmpty);

        if (regen) {
          File(actualOutputFile).copySync(output);
        } else {
          final actualOutput = File(actualOutputFile).readAsStringSync();
          final expectedOutput = File(output).readAsStringSync();

          expectString(actualOutput, expectedOutput);
        }
        await expectValidSwift([inputFile, actualOutputFile]);
      }, timeout: const Timeout(Duration(minutes: 5)));
    }

    filterTest(
      'A: Filtering by name',
      'filter_test_output_a.swift',
      [
        includeByName({'Engine'}),
      ],
      expectedIncluded: {'EngineWrapper'},
    );

    filterTest(
      'B: Filtering by type',
      'filter_test_output_b.swift',
      [Visitor(classDecl: (c) => c.isIncluded = true)],
      expectedIncluded: {
        'ElectricCarWrapper',
        'CarWrapper',
        'GarageWrapper',
        'DoorWrapper',
        'BicycleWrapper',
        'VehicleWrapper',
      },
    );

    filterTest('C: Nonexistent declaration', 'filter_test_output_c.swift', [
      includeByName({'Ship'}),
    ], expectedIncluded: const {});

    filterTest(
      'D: Stubbed declarations',
      'filter_test_output_d.swift',
      [
        includeByName({'Vehicle'}),
      ],
      expectedIncluded: {'VehicleWrapper'},
    );

    // Parent should be stubbed.
    filterTest(
      'E: Nested declarations, child included, parent excluded',
      'filter_test_output_e.swift',
      [
        includeByName({'Door'}),
      ],
      expectedIncluded: {'DoorWrapper'},
    );

    // Parent should be stubbed.
    filterTest(
      'F: Nested declarations, child stubbed, parent excluded',
      'filter_test_output_f.swift',
      [
        includeByName({'openDoor'}),
      ],
      expectedIncluded: {'GlobalsWrapper'},
    );

    // Child should be stubbed.
    filterTest(
      'G: Nested declarations, child excluded, parent included',
      'filter_test_output_g.swift',
      [
        includeByName({'Garage'}),
      ],
      expectedIncluded: {'GarageWrapper'},
    );

    // Child should be omitted.
    filterTest(
      'H: Nested declarations, child excluded, parent stubbed',
      'filter_test_output_h.swift',
      [
        includeByName({'listGarageVehicles'}),
      ],
      expectedIncluded: {'GlobalsWrapper'},
    );

    test(
      'Empty visitors logs severe error and produces empty wrapper',
      () async {
        final actualOutputFile = p.join(tempDir, 'empty_visitors.g.swift');
        final records = <LogRecord>[];
        final logger = Logger.detached('empty_visitors_test')
          ..level = Level.ALL;
        logger.onRecord.listen(records.add);

        final result = await Swift2ObjCGenerator(
          inputs: [
            FilesInputConfig(files: [Uri.file(inputFile)]),
          ],
          outputFile: Uri.file(actualOutputFile),
          tempDir: Directory(tempDir).uri,
          preamble: '// Test preamble text',
          visitors: const [],
        ).generate(logger: logger);

        expect(result.includedInterfaces, isEmpty);

        final severeLogs = records
            .where((r) => r.level == Level.SEVERE)
            .map((r) => r.message)
            .toList();
        expect(severeLogs, contains(contains('No visitors were provided')));

        final actualOutput = File(actualOutputFile).readAsStringSync();
        final expectedOutput = File(
          p.join(thisDir, 'filter_test_output_c.swift'),
        ).readAsStringSync();
        expectString(actualOutput, expectedOutput);
        await expectValidSwift([inputFile, actualOutputFile]);
      },
      timeout: const Timeout(Duration(minutes: 5)),
    );

    test('Tuple wrappers are reported in includedInterfaces', () async {
      final tupleDir = Directory.systemTemp.createTempSync(
        'swift2objc_tuple_result_',
      );
      addTearDown(() => tupleDir.deleteSync(recursive: true));
      final tupleInput = File(p.join(tupleDir.path, 'input.swift'))
        ..writeAsStringSync('''
import Foundation

public class TupleHost {
  public func pair() -> (Int, String) {
    return (1, "a")
  }
}
''');
      final tupleOutput = File(p.join(tupleDir.path, 'output.swift'));

      final result = await Swift2ObjCGenerator(
        inputs: [
          FilesInputConfig(files: [tupleInput.uri]),
        ],
        outputFile: tupleOutput.uri,
        tempDir: tupleDir.uri,
        visitors: [
          includeByName({'TupleHost'}),
        ],
      ).generate(logger: Logger.root);

      expect(
        result.includedInterfaces,
        unorderedEquals(['TupleHostWrapper', startsWith('Tuple_')]),
      );
      expect(result.includedExtensionTargets, isEmpty);
    }, timeout: const Timeout(Duration(minutes: 5)));

    test('Extension targets on included and stubbed types are reported in '
        'includedExtensionTargets', () async {
      final extDir = Directory.systemTemp.createTempSync(
        'swift2objc_ext_result_',
      );
      addTearDown(() => extDir.deleteSync(recursive: true));
      final extInput = File(p.join(extDir.path, 'input.swift'))
        ..writeAsStringSync('''
import Foundation

public class IncludedHost {
  public var value: Int = 1
}

public extension IncludedHost {
  func extra() -> Int { value }
}

public class StubbedHost {
  public var value: Int = 2
}

public extension StubbedHost {
  func stubExtra() -> Int { value }
}

public class ExcludedHost {
  public var value: Int = 3
}

public extension ExcludedHost {
  func excludedExtra() -> Int { value }
}
''');
      final extOutput = File(p.join(extDir.path, 'output.swift'));

      final result = await Swift2ObjCGenerator(
        inputs: [
          FilesInputConfig(files: [extInput.uri]),
        ],
        outputFile: extOutput.uri,
        tempDir: extDir.uri,
        visitors: [
          Visitor(
            classDecl: (node) {
              if (node.name == 'IncludedHost') {
                node.isIncluded = true;
              }
            },
            extension: (node) {
              if (node.extendedType.name == 'IncludedHost' ||
                  node.extendedType.name == 'StubbedHost') {
                node.isIncluded = true;
              }
            },
          ),
        ],
      ).generate(logger: Logger.root);

      expect(result.includedInterfaces, {'IncludedHostWrapper'});
      expect(result.includedExtensionTargets, {
        'IncludedHostWrapper',
        'StubbedHostWrapper',
      });
      expect(
        () => result.includedInterfaces.add('Mutated'),
        throwsUnsupportedError,
      );
      expect(
        () => result.includedExtensionTargets.add('Mutated'),
        throwsUnsupportedError,
      );
    }, timeout: const Timeout(Duration(minutes: 5)));
  });
}
