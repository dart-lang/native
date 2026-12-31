// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

// Objective C support is only available on mac.
@TestOn('mac-os')
library;

import 'dart:io';

import 'package:ffigen/ffigen.dart';
import 'package:path/path.dart' as path;
import 'package:test/test.dart';

import '../test_utils.dart';

const _includedBlocks = {
  'InterfaceBlock',
  'NullableInterfaceBlock',
  'ProtocolParamBlock',
  'StructBlock',
  'NestedStructBlock',
  'RecursiveStructBlock',
  'UnionBlock',
  'EnumBlock',
  'PointerBlock',
  'TypealiasBlock',
  'FuncPtrBlock',
  'NestedBlockBlock',
  'MixedAvailabilityBlock',
  'DeprecatedBlock',
  'AlwaysDeprecatedBlock',
  'AlwaysAvailableBlock',
  'DeprecatedAndNewerBlock',
};

Future<String> _generateObjC() async {
  final dir = path.join(packagePathForTests, 'test', 'native_objc_test');
  final dartPath = path.join(dir, 'api_availability_test_bindings.g.dart');
  final objcPath = path.join(dir, 'api_availability_test_bindings.g.m');
  addTearDown(() {
    for (final p in [dartPath, objcPath]) {
      final f = File(p);
      if (f.existsSync()) f.deleteSync();
    }
  });

  final generator = FfiGenerator(
    output: Output(
      dart: DartOutput(path: Uri.file(dartPath)),
      objectiveCFile: Uri.file(objcPath),
      format: false,
      style: const DynamicLibraryBindings(
        wrapperName: 'ApiAvailabilityTestObjCLibrary',
        wrapperDocComment: 'Tests Objective-C API availability annotations',
      ),
    ),
    input: Input(
      entryPoints: [Uri.file(path.join(dir, 'api_availability_test.h'))],
    ),
    objectiveC: const ObjectiveC(),
    visitors: [
      Visitor(
        objCInterface: (node) {
          node.isIncluded = const {
            'AvailInterface',
            'NewerInterface',
          }.contains(node.originalName);
        },
        objCProtocol: (node) {
          node.isIncluded = node.originalName == 'AvailProtocol';
        },
        enumClass: (node) {
          if (node.originalName == 'AvailEnum') {
            node.silenceWarning = true;
          }
        },
        typealias: (node) {
          node.isIncluded = _includedBlocks.contains(node.originalName)
              ? TypealiasInclude.always
              : TypealiasInclude.never;
        },
      ),
    ],
  );

  await generator.generate(logger: createTestLogger());
  return File(objcPath).readAsStringSync();
}

void main() {
  group('ObjC API availability annotations', () {
    test('emits availability attributes for each block type', () async {
      final objc = await _generateObjC();

      // AvailInterface (macos 12.0, ios 15.0)
      expect(
        objc,
        matches(
          RegExp(
            r'__attribute__\(\(availability\(ios, introduced=15\.0\.0\)\)\) '
            r'__attribute__\(\(availability\(macos, introduced=12\.0\.0\)\)\)\n'
            r'__attribute__\(\(visibility\("default"\)\)\)\n'
            r'@interface ',
          ),
        ),
      );

      // AvailStruct (macos 12.1)
      expect(
        objc,
        matches(
          RegExp(
            r'__attribute__\(\(availability\(macos, introduced=12\.1\.0\)\)\)\n'
            r'typedef void +\(\^_ListenerTrampoline(?:_\d+)?\)'
            r'\(struct AvailStruct arg0\);',
          ),
        ),
      );

      // AvailNestedStruct (macos 12.1)
      expect(
        objc,
        matches(
          RegExp(
            r'__attribute__\(\(availability\(macos, introduced=12\.1\.0\)\)\)\n'
            r'typedef void +\(\^_ListenerTrampoline(?:_\d+)?\)'
            r'\(struct AvailNestedStruct arg0\);',
          ),
        ),
      );

      // AvailRecursiveStruct (macos 12.1)
      expect(
        objc,
        matches(
          RegExp(
            r'__attribute__\(\(availability\(macos, introduced=12\.1\.0\)\)\)\n'
            r'typedef void +\(\^_ListenerTrampoline(?:_\d+)?\)'
            r'\(struct AvailRecursiveStruct arg0\);',
          ),
        ),
      );

      // Pointer to AvailStruct (macos 12.1)
      expect(
        objc,
        matches(
          RegExp(
            r'__attribute__\(\(availability\(macos, introduced=12\.1\.0\)\)\)\n'
            r'typedef void +\(\^_ListenerTrampoline(?:_\d+)?\)'
            r'\(struct AvailStruct \* arg0\);',
          ),
        ),
      );

      // AvailUnion (macos 12.2)
      expect(
        objc,
        matches(
          RegExp(
            r'__attribute__\(\(availability\(macos, introduced=12\.2\.0\)\)\)\n'
            r'typedef void +\(\^_ListenerTrampoline(?:_\d+)?\)'
            r'\(union AvailUnion arg0\);',
          ),
        ),
      );

      // AvailEnum (macos 12.3)
      expect(
        objc,
        matches(
          RegExp(
            r'__attribute__\(\(availability\(macos, introduced=12\.3\.0\)\)\)\n'
            r'typedef void +\(\^_ListenerTrampoline(?:_\d+)?\)'
            r'\(AvailEnum arg0\);',
          ),
        ),
      );

      // AvailFnPtr (void (*)(AvailEnum) -> macos 12.3)
      expect(
        objc,
        matches(
          RegExp(
            r'__attribute__\(\(availability\(macos, introduced=12\.3\.0\)\)\)\n'
            r'typedef void +\(\^_ListenerTrampoline(?:_\d+)?\)'
            r'\(void \(\*arg0\)\(AvailEnum\)\);',
          ),
        ),
      );

      // MixedAvailabilityBlock (ios unavailable, macos 14.0)
      expect(
        objc,
        matches(
          RegExp(
            r'__attribute__\(\(availability\(ios, unavailable\)\)\) '
            r'__attribute__\(\(availability\(macos, introduced=14\.0\.0\)\)\)\n'
            r'typedef void +\(\^_ListenerTrampoline(?:_\d+)?\)'
            r'\(id arg0, id arg1, struct IosUnavailStruct arg2\);',
          ),
        ),
      );

      // DeprecatedStruct (macos introduced=10.15, deprecated=13.0)
      expect(
        objc,
        matches(
          RegExp(
            r'__attribute__\(\(availability\(macos, '
            r'introduced=10\.15\.0, deprecated=13\.0\.0\)\)\)\n'
            r'typedef void +\(\^_ListenerTrampoline(?:_\d+)?\)'
            r'\(struct DeprecatedStruct arg0\);',
          ),
        ),
      );

      // AlwaysDeprecatedStruct
      expect(
        objc,
        matches(
          RegExp(
            r'__attribute__\(\(deprecated\)\)\n'
            r'typedef void +\(\^_ListenerTrampoline(?:_\d+)?\)'
            r'\(struct AlwaysDeprecatedStruct arg0\);',
          ),
        ),
      );

      // DeprecatedAndNewerBlock
      expect(
        objc,
        matches(
          RegExp(
            r'__attribute__\(\(deprecated\)\) '
            r'__attribute__\(\(availability\(ios, introduced=17\.0\.0\)\)\) '
            r'__attribute__\(\(availability\(macos, introduced=14\.0\.0\)\)\)\n'
            r'typedef void +\(\^_ListenerTrampoline(?:_\d+)?\)'
            r'\(struct AlwaysDeprecatedStruct arg0, id arg1\);',
          ),
        ),
      );

      // AlwaysAvailableBlock (int arg -> no attribute line before typedef)
      expect(
        objc,
        matches(
          RegExp(
            r'\n\ntypedef void +\(\^_ListenerTrampoline(?:_\d+)?\)'
            r'\(int arg0\);',
          ),
        ),
      );

      // Protocol trampoline for -[AvailProtocol handleInterface:]
      // (NewerInterface macos 14.0, ios 17.0)
      expect(
        objc,
        matches(
          RegExp(
            r'__attribute__\(\(availability\(ios, introduced=17\.0\.0\)\)\) '
            r'__attribute__\(\(availability\(macos, introduced=14\.0\.0\)\)\)\n'
            r'__attribute__\(\(visibility\("default"\)\)\) '
            r'__attribute__\(\(used\)\)\n'
            r'void +_\w+_protocolTrampoline',
          ),
        ),
      );
    });

    test(
      'generated ObjC compiles cleanly with clang availability checks',
      () async {
        final dir = path.join(packagePathForTests, 'test', 'native_objc_test');
        final objcPath = path.join(dir, 'api_availability_test_bindings.g.m');
        await _generateObjC();

        final result = Process.runSync('clang', [
          '-fobjc-arc',
          '-fsyntax-only',
          '-mmacosx-version-min=11.0',
          '-Werror=unguarded-availability-new',
          '-Werror=unguarded-availability',
          objcPath,
        ]);
        expect(
          result.exitCode,
          0,
          reason: '${result.stdout}\n${result.stderr}',
        );
      },
    );
  });
}
