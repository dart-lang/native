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
      List<Visitor> visitors,
    ) {
      test(name, () async {
        final output = p.join(thisDir, expectedOutputFile);
        final actualOutputFile = p.join(
          tempDir,
          '${p.basenameWithoutExtension(output)}.g.swift',
        );

        await Swift2ObjCGenerator(
          inputs: [
            FilesInputConfig(files: [Uri.file(inputFile)]),
          ],
          outputFile: Uri.file(actualOutputFile),
          tempDir: Directory(tempDir).uri,
          preamble: '// Test preamble text',
          visitors: visitors,
        ).generate(logger: Logger.root);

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

    Visitor includeByName(String name) => Visitor(
      swiftClass: (node) {
        if (node.originalName == name) node.isIncluded = true;
      },
      struct: (node) {
        if (node.originalName == name) node.isIncluded = true;
      },
      enumClass: (node) {
        if (node.originalName == name) node.isIncluded = true;
      },
      func: (node) {
        if (node.originalName == name) node.isIncluded = true;
      },
      global: (node) {
        if (node.originalName == name) node.isIncluded = true;
      },
    );

    filterTest('A: Filtering by name', 'filter_test_output_a.swift', [
      includeByName('Engine'),
    ]);

    filterTest('B: Filtering by type', 'filter_test_output_b.swift', [
      Visitor(swiftClass: (node) => node.isIncluded = true),
    ]);

    filterTest('C: Nonexistent declaration', 'filter_test_output_c.swift', [
      includeByName('Ship'),
    ]);

    filterTest('D: Stubbed declarations', 'filter_test_output_d.swift', [
      includeByName('Vehicle'),
    ]);

    // Parent should be stubbed.
    filterTest(
      'E: Nested declarations, child included, parent excluded',
      'filter_test_output_e.swift',
      [includeByName('Door')],
    );

    // Parent should be stubbed.
    filterTest(
      'F: Nested declarations, child stubbed, parent excluded',
      'filter_test_output_f.swift',
      [includeByName('openDoor')],
    );

    // Child should be stubbed.
    filterTest(
      'G: Nested declarations, child excluded, parent included',
      'filter_test_output_g.swift',
      [includeByName('Garage')],
    );

    // Child should be omitted.
    filterTest(
      'H: Nested declarations, child excluded, parent stubbed',
      'filter_test_output_h.swift',
      [includeByName('listGarageVehicles')],
    );
  });
}
