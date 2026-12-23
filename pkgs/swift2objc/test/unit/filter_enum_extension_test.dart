// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

// Tests for enum and extension filtering (issue #3931).

import 'dart:io';

import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:swift2objc/src/ast/ast.dart' hide Visitor;
import 'package:swift2objc/src/context.dart';
import 'package:swift2objc/src/transformer/transformer.dart';
import 'package:swift2objc/swift2objc.dart';
import 'package:test/test.dart';

import '../utils.dart';
import 'ast_test_utils.dart';

void main() {
  final context = Context(Logger.root);

  group('stubbed enum filtering', () {
    test(
      'stubbed enum does not leak cases, members, or transitive dependencies',
      () {
        final casePayload = makeClass('CasePayload');
        final methodOnlyDep = makeClass('MethodOnlyDep');
        final propOnlyDep = makeClass('PropOnlyDep');
        final initOnlyDep = makeClass('InitOnlyDep');

        final excludedEnum = makeEnum(
          'ExcludedEnum',
          cases: [
            makeEnumCase('e:ExcludedEnum:plain', 'plain'),
            makeEnumCase(
              'e:ExcludedEnum:withPayload',
              'withPayload',
              params: [
                EnumCaseParam(name: 'value', type: casePayload.asDeclaredType),
              ],
            ),
          ],
          methods: [
            makeMethod(
              'e:ExcludedEnum:m',
              'getDep',
              methodOnlyDep.asDeclaredType,
            ),
          ],
          properties: [
            makeProp('e:ExcludedEnum:p', 'depProp', propOnlyDep.asDeclaredType),
          ],
          initializers: [
            makeInit(
              'e:ExcludedEnum:init',
              params: [
                Parameter(name: 'dep', type: initOnlyDep.asDeclaredType),
              ],
            ),
          ],
        );

        final includedClass = makeClass(
          'IncludedClass',
          properties: [
            makeProp(
              'c:IncludedClass:enumProp',
              'enumProp',
              excludedEnum.asDeclaredType,
            ),
          ],
        );

        final result = transform(
          context,
          [
            includedClass,
            excludedEnum,
            casePayload,
            methodOnlyDep,
            propOnlyDep,
            initOnlyDep,
          ],
          visitors: [
            includeByName({'IncludedClass'}),
          ],
        );

        final classes = result.whereType<ClassDeclaration>().toList();
        expect(
          classes.map((c) => c.name),
          unorderedEquals(['IncludedClassWrapper', 'ExcludedEnumWrapper']),
        );

        final enumWrapper = classes.singleWhere(
          (c) => c.name == 'ExcludedEnumWrapper',
        );
        expect(enumWrapper.isStub, isTrue);
        expect(enumWrapper.methods, isEmpty);
        expect(enumWrapper.properties, isEmpty);
        expect(enumWrapper.initializers, isEmpty);
      },
    );

    test(
      'included enum emits cases and stubs case-payload deps without leaking',
      () {
        final deepHidden = makeClass('DeepHidden');
        final payloadClass = makeClass(
          'PayloadClass',
          properties: [
            makeProp(
              'c:PayloadClass:hidden',
              'hidden',
              deepHidden.asDeclaredType,
            ),
          ],
        );
        final payloadEnumDep = makeClass('PayloadEnumDep');
        final payloadEnum = makeEnum(
          'PayloadEnum',
          cases: [
            makeEnumCase(
              'e:PayloadEnum:nested',
              'nested',
              params: [
                EnumCaseParam(name: 'dep', type: payloadEnumDep.asDeclaredType),
              ],
            ),
          ],
        );

        final includedEnum = makeEnum(
          'IncludedEnum',
          cases: [
            makeEnumCase('e:IncludedEnum:empty', 'empty'),
            makeEnumCase(
              'e:IncludedEnum:withClass',
              'withClass',
              params: [
                EnumCaseParam(name: 'item', type: payloadClass.asDeclaredType),
              ],
            ),
            makeEnumCase(
              'e:IncludedEnum:withEnum',
              'withEnum',
              params: [
                EnumCaseParam(name: 'sub', type: payloadEnum.asDeclaredType),
              ],
            ),
          ],
          methods: [makeMethod('e:IncludedEnum:fn', 'helper', intType)],
          properties: [makeProp('e:IncludedEnum:prop', 'code', intType)],
        );

        final result = transform(
          context,
          [includedEnum, payloadClass, deepHidden, payloadEnum, payloadEnumDep],
          visitors: [
            includeByName({'IncludedEnum'}),
          ],
        );

        final classes = result.whereType<ClassDeclaration>().toList();
        expect(
          classes.map((c) => c.name),
          unorderedEquals([
            'IncludedEnumWrapper',
            'PayloadClassWrapper',
            'PayloadEnumWrapper',
          ]),
        );

        final includedWrapper = classes.singleWhere(
          (c) => c.name == 'IncludedEnumWrapper',
        );
        expect(includedWrapper.isStub, isFalse);
        expect(
          includedWrapper.properties.map((p) => p.name),
          unorderedEquals(['empty', 'code']),
        );
        expect(
          includedWrapper.methods.map((m) => m.name),
          unorderedEquals(['withClass', 'withEnum', 'helper']),
        );

        final payloadClassWrapper = classes.singleWhere(
          (c) => c.name == 'PayloadClassWrapper',
        );
        expect(payloadClassWrapper.isStub, isTrue);
        expect(payloadClassWrapper.properties, isEmpty);

        final payloadEnumWrapper = classes.singleWhere(
          (c) => c.name == 'PayloadEnumWrapper',
        );
        expect(payloadEnumWrapper.isStub, isTrue);
        expect(payloadEnumWrapper.methods, isEmpty);
        expect(payloadEnumWrapper.properties, isEmpty);
      },
    );
  });

  group('extension filtering', () {
    test('extension on excluded class, struct, and enum does not leak', () {
      final extDep = makeClass('ExtDep');
      final excludedClass = makeClass('ExcludedClass');
      final excludedStruct = makeStruct('ExcludedStruct');
      final excludedEnum = makeEnum('ExcludedEnum');
      final includedClass = makeClass('IncludedClass');

      final classExt = makeExtension(
        excludedClass,
        methods: [
          makeMethod(
            'c:ExcludedClass:extMethod',
            'extMethod',
            extDep.asDeclaredType,
            isExtensionMember: true,
          ),
        ],
      );
      final structExt = makeExtension(
        excludedStruct,
        properties: [
          makeProp(
            's:ExcludedStruct:extProp',
            'extProp',
            extDep.asDeclaredType,
            isExtensionMember: true,
          ),
        ],
      );
      final enumExt = makeExtension(
        excludedEnum,
        methods: [
          makeMethod(
            'e:ExcludedEnum:extMethod',
            'extEnumMethod',
            extDep.asDeclaredType,
            isExtensionMember: true,
          ),
        ],
      );

      final result = transform(
        context,
        [
          classExt,
          structExt,
          enumExt,
          excludedClass,
          excludedStruct,
          excludedEnum,
          extDep,
          includedClass,
        ],
        visitors: [
          includeByName({'IncludedClass'}),
        ],
      );

      expect(result.whereType<ExtensionDeclaration>(), isEmpty);
      expect(
        result.whereType<ClassDeclaration>().map((c) => c.name),
        equals(['IncludedClassWrapper']),
      );
    });

    test('extension on stubbed class, struct, and enum does not leak', () {
      final extDep = makeClass('ExtDep');
      final stubbedClass = makeClass('StubbedClass');
      final stubbedStruct = makeStruct('StubbedStruct');
      final stubbedEnum = makeEnum(
        'StubbedEnum',
        cases: [makeEnumCase('e:StubbedEnum:only', 'only')],
      );

      final classExt = makeExtension(
        stubbedClass,
        methods: [
          makeMethod(
            'c:StubbedClass:extMethod',
            'extMethod',
            extDep.asDeclaredType,
            isExtensionMember: true,
          ),
        ],
      );
      final structExt = makeExtension(
        stubbedStruct,
        properties: [
          makeProp(
            's:StubbedStruct:extProp',
            'extProp',
            extDep.asDeclaredType,
            isExtensionMember: true,
          ),
        ],
      );
      final enumExt = makeExtension(
        stubbedEnum,
        methods: [
          makeMethod(
            'e:StubbedEnum:extMethod',
            'extEnumMethod',
            extDep.asDeclaredType,
            isExtensionMember: true,
          ),
        ],
      );

      final includedClass = makeClass(
        'IncludedClass',
        properties: [
          makeProp('c:IncludedClass:c', 'c', stubbedClass.asDeclaredType),
          makeProp('c:IncludedClass:s', 's', stubbedStruct.asDeclaredType),
          makeProp('c:IncludedClass:e', 'e', stubbedEnum.asDeclaredType),
        ],
      );

      final result = transform(
        context,
        [
          includedClass,
          stubbedClass,
          classExt,
          stubbedStruct,
          structExt,
          stubbedEnum,
          enumExt,
          extDep,
        ],
        visitors: [
          includeByName({'IncludedClass'}),
        ],
      );

      expect(result.whereType<ExtensionDeclaration>(), isEmpty);
      final classes = result.whereType<ClassDeclaration>().toList();
      expect(
        classes.map((c) => c.name),
        unorderedEquals([
          'IncludedClassWrapper',
          'StubbedClassWrapper',
          'StubbedStructWrapper',
          'StubbedEnumWrapper',
        ]),
      );
      for (final stubName in [
        'StubbedClassWrapper',
        'StubbedStructWrapper',
        'StubbedEnumWrapper',
      ]) {
        final stub = classes.singleWhere((c) => c.name == stubName);
        expect(stub.isStub, isTrue);
        expect(stub.methods, isEmpty);
        expect(stub.properties, isEmpty);
        expect(stub.initializers, isEmpty);
      }
    });

    test(
      'extension on included type is emitted regardless of declaration order',
      () {
        final deepHidden = makeClass('DeepHidden');
        final extDep = makeClass(
          'ExtDep',
          properties: [
            makeProp('c:ExtDep:hidden', 'hidden', deepHidden.asDeclaredType),
          ],
        );
        final includedClass = makeClass('IncludedClass');
        final classExt = makeExtension(
          includedClass,
          methods: [
            makeMethod(
              'c:IncludedClass:extMethod',
              'extMethod',
              extDep.asDeclaredType,
              isExtensionMember: true,
            ),
          ],
        );

        // Put ExtensionDeclaration before IncludedClass to verify order
        // independence.
        final result = transform(
          context,
          [classExt, includedClass, extDep, deepHidden],
          visitors: [
            includeByName({'IncludedClass'}),
          ],
        );

        final classes = result.whereType<ClassDeclaration>().toList();
        expect(
          classes.map((c) => c.name),
          unorderedEquals(['IncludedClassWrapper', 'ExtDepWrapper']),
        );
        final depWrapper = classes.singleWhere(
          (c) => c.name == 'ExtDepWrapper',
        );
        expect(depWrapper.isStub, isTrue);
        expect(depWrapper.properties, isEmpty);

        final extensions = result.whereType<ExtensionDeclaration>().toList();
        expect(extensions, hasLength(1));
        expect(
          extensions.single.extendedType.declaration.name,
          equals('IncludedClassWrapper'),
        );
        expect(
          extensions.single.methods.map((m) => m.name),
          equals(['extMethod']),
        );
      },
    );

    test(
      'extension on included nested type is emitted when placed before outer',
      () {
        final extDep = makeClass('ExtDep');
        final inner = makeClass('Inner');
        final outer = makeClass('Outer', nestedDeclarations: [inner]);
        inner.nestingParent = outer;

        final innerExt = makeExtension(
          inner,
          methods: [
            makeMethod(
              'c:Outer:Inner:extMethod',
              'nestedExtMethod',
              extDep.asDeclaredType,
              isExtensionMember: true,
            ),
          ],
        );

        final result = transform(
          context,
          [innerExt, outer, extDep],
          visitors: [
            includeByName({'Inner'}),
          ],
        );

        final classes = result.whereType<ClassDeclaration>().toList();
        expect(
          classes.map((c) => c.name),
          unorderedEquals(['OuterWrapper', 'ExtDepWrapper']),
        );
        final outerWrapper = classes.singleWhere(
          (c) => c.name == 'OuterWrapper',
        );
        expect(outerWrapper.isStub, isTrue);
        final innerWrapper =
            outerWrapper.nestedDeclarations.single as ClassDeclaration;
        expect(innerWrapper.name, equals('InnerWrapper'));
        expect(innerWrapper.isStub, isFalse);

        final extensions = result.whereType<ExtensionDeclaration>().toList();
        expect(extensions, hasLength(1));
        expect(extensions.single.extendedType.declaration, same(innerWrapper));
        expect(
          extensions.single.methods.map((m) => m.name),
          equals(['nestedExtMethod']),
        );
      },
    );

    test(
      'extension on included enum is emitted and stubs extension dependency',
      () {
        final extDep = makeClass('ExtDep');
        final includedEnum = makeEnum(
          'IncludedEnum',
          cases: [makeEnumCase('e:IncludedEnum:only', 'only')],
        );
        final enumExt = makeExtension(
          includedEnum,
          methods: [
            makeMethod(
              'e:IncludedEnum:extMethod',
              'extEnumMethod',
              extDep.asDeclaredType,
              isExtensionMember: true,
            ),
          ],
        );

        final result = transform(
          context,
          [enumExt, includedEnum, extDep],
          visitors: [
            includeByName({'IncludedEnum'}),
          ],
        );

        final classes = result.whereType<ClassDeclaration>().toList();
        expect(
          classes.map((c) => c.name),
          unorderedEquals(['IncludedEnumWrapper', 'ExtDepWrapper']),
        );
        final enumWrapper = classes.singleWhere(
          (c) => c.name == 'IncludedEnumWrapper',
        );
        expect(enumWrapper.isStub, isFalse);
        expect(enumWrapper.properties.map((p) => p.name), equals(['only']));

        final extensions = result.whereType<ExtensionDeclaration>().toList();
        expect(extensions, hasLength(1));
        expect(
          extensions.single.extendedType.declaration.name,
          equals('IncludedEnumWrapper'),
        );
        expect(
          extensions.single.methods.map((m) => m.name),
          equals(['extEnumMethod']),
        );
      },
    );
  });

  group('end-to-end Swift filtering', testOn: 'mac-os', () {
    late Directory tempDir;
    late String inputFile;

    const swiftSource = '''
import Foundation

public class CasePayload {
  public init() {}
  public func leakedPayloadFunc() -> Int { return 1 }
}

public class EnumMemberDep {
  public init() {}
}

public class ExtDep {
  public init() {}
  public func leakedExtDepFunc() -> Int { return 2 }
}

public enum FilteredEnum {
  case plain
  case loaded(CasePayload)

  public func enumMethod() -> EnumMemberDep {
    return EnumMemberDep()
  }
}

public extension FilteredEnum {
  func enumExtMethod() -> ExtDep {
    return ExtDep()
  }
}

public class StubbedTarget {
  public init() {}
  public func targetMethod() -> Int { return 3 }
}

public extension StubbedTarget {
  func targetExtMethod() -> ExtDep {
    return ExtDep()
  }
}

public class ExcludedTarget {
  public init() {}
}

public extension ExcludedTarget {
  func excludedExtMethod() -> ExtDep {
    return ExtDep()
  }
}

public class RootApi {
  public init() {}
  public func getEnum() -> FilteredEnum { return .plain }
  public func getTarget() -> StubbedTarget { return StubbedTarget() }
}

public extension RootApi {
  func rootExtMethod() -> ExtDep {
    return ExtDep()
  }
}

public class OuterContainer {
  public init() {}
  public class NestedApi {
    public init() {}
  }
}

public extension OuterContainer.NestedApi {
  func nestedExtMethod() -> ExtDep {
    return ExtDep()
  }
}

public class MemberFilteredApi {
  public var keptProp: Int = 1
  public var droppedProp: CasePayload = CasePayload()
  public init() {}
  public init(dep: EnumMemberDep) {}
  public func keptMethod() -> Int { return 4 }
  public func droppedMethod() -> ExtDep { return ExtDep() }
}
''';

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync(
        'swift2objc_filter_enum_ext_',
      );
      inputFile = p.join(tempDir.path, 'input.swift');
      File(inputFile).writeAsStringSync(swiftSource);
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    Future<String> generateFiltered(
      String outputName,
      List<Visitor> visitors,
    ) async {
      final outputFile = p.join(tempDir.path, outputName);
      final workDir = Directory(p.join(tempDir.path, '${outputName}_work'))
        ..createSync();
      await Swift2ObjCGenerator(
        inputs: [
          FilesInputConfig(files: [Uri.file(inputFile)]),
        ],
        outputFile: Uri.file(outputFile),
        tempDir: workDir.uri,
        visitors: visitors,
      ).generate(logger: Logger.root);
      await expectValidSwift([inputFile, outputFile]);
      return File(outputFile).readAsStringSync();
    }

    test('stubbed enum and stubbed/excluded extensions do not leak', () async {
      final output = await generateFiltered('root_only.swift', [
        includeByName({'RootApi'}),
      ]);

      // Included class and its own extension + stubbed ExtDep are emitted.
      expect(output, contains('class RootApiWrapper'));
      expect(output, contains('extension RootApiWrapper'));
      expect(output, contains('rootExtMethod'));
      expect(output, contains('class ExtDepWrapper'));
      expect(output, isNot(contains('leakedExtDepFunc')));

      // Stubbed enum and stubbed target have wrappers with no members/cases.
      expect(output, contains('class FilteredEnumWrapper'));
      expect(output, isNot(contains('var plain')));
      expect(output, isNot(contains('func loaded')));
      expect(output, isNot(contains('enumMethod')));
      expect(output, isNot(contains('enumExtMethod')));
      expect(output, isNot(contains('extension FilteredEnumWrapper')));
      expect(output, isNot(contains('CasePayloadWrapper')));
      expect(output, isNot(contains('EnumMemberDepWrapper')));

      expect(output, contains('class StubbedTargetWrapper'));
      expect(output, isNot(contains('targetMethod')));
      expect(output, isNot(contains('targetExtMethod')));
      expect(output, isNot(contains('extension StubbedTargetWrapper')));

      // Completely excluded type and its extension are absent.
      expect(output, isNot(contains('ExcludedTarget')));
      expect(output, isNot(contains('excludedExtMethod')));
    }, timeout: const Timeout(Duration(minutes: 5)));

    test('included enum emits cases, members, and its extension', () async {
      final output = await generateFiltered('enum_only.swift', [
        includeByName({'FilteredEnum'}),
      ]);

      expect(output, contains('class FilteredEnumWrapper'));
      expect(output, contains('var plain'));
      expect(output, contains('func loaded'));
      expect(output, contains('enumMethod'));
      expect(output, contains('extension FilteredEnumWrapper'));
      expect(output, contains('enumExtMethod'));

      // Direct dependencies are stubbed without leaking their members.
      expect(output, contains('class CasePayloadWrapper'));
      expect(output, isNot(contains('leakedPayloadFunc')));
      expect(output, contains('class EnumMemberDepWrapper'));
      expect(output, contains('class ExtDepWrapper'));
      expect(output, isNot(contains('leakedExtDepFunc')));

      // Unrelated types and extensions are absent.
      expect(output, isNot(contains('RootApi')));
      expect(output, isNot(contains('StubbedTarget')));
      expect(output, isNot(contains('ExcludedTarget')));
    }, timeout: const Timeout(Duration(minutes: 5)));

    test('included nested type emits its extension cleanly', () async {
      final output = await generateFiltered('nested_only.swift', [
        includeByName({'NestedApi'}),
      ]);

      expect(output, contains('class OuterContainerWrapper'));
      expect(output, contains('class NestedApiWrapper'));
      expect(
        output,
        contains('extension OuterContainerWrapper.NestedApiWrapper'),
      );
      expect(output, contains('nestedExtMethod'));
      expect(output, contains('class ExtDepWrapper'));
      expect(output, isNot(contains('leakedExtDepFunc')));
      expect(output, isNot(contains('ExcludedTarget')));
      expect(output, isNot(contains('FilteredEnum')));
    }, timeout: const Timeout(Duration(minutes: 5)));

    test(
      'excluding method, property, and initializer omits them and their deps',
      () async {
        final output = await generateFiltered('member_filtered.swift', [
          Visitor(
            classDecl: (c) {
              if (c.name == 'MemberFilteredApi') c.isIncluded = true;
            },
            property: (p) {
              if (p.name == 'droppedProp') p.isIncluded = false;
            },
            method: (m) {
              if (m.name == 'droppedMethod') m.isIncluded = false;
            },
            initializer: (i) {
              if (i.params.isNotEmpty) i.isIncluded = false;
            },
          ),
        ]);

        expect(output, contains('class MemberFilteredApiWrapper'));
        expect(output, contains('var keptProp'));
        expect(output, contains('func keptMethod'));
        expect(output, contains('override public init()'));
        expect(output, isNot(contains('droppedProp')));
        expect(output, isNot(contains('droppedMethod')));
        expect(output, isNot(contains('CasePayloadWrapper')));
        expect(output, isNot(contains('EnumMemberDepWrapper')));
        expect(output, isNot(contains('ExtDepWrapper')));
      },
      timeout: const Timeout(Duration(minutes: 5)),
    );

    test('excluding enum case omits case and its payload dependency', () async {
      final output = await generateFiltered('enum_case_filtered.swift', [
        Visitor(
          enumClass: (e) {
            if (e.name == 'FilteredEnum') e.isIncluded = true;
          },
          enumCase: (c) {
            if (c.name == 'loaded') c.isIncluded = false;
          },
        ),
      ]);

      expect(output, contains('class FilteredEnumWrapper'));
      expect(output, contains('var plain'));
      expect(output, isNot(contains('func loaded')));
      expect(output, isNot(contains('CasePayloadWrapper')));
    }, timeout: const Timeout(Duration(minutes: 5)));

    test(
      'includeExtensions = false omits extension on included class',
      () async {
        final output = await generateFiltered('no_extensions.swift', [
          Visitor(
            classDecl: (c) {
              if (c.name == 'RootApi') {
                c.isIncluded = true;
                c.includeExtensions = false;
              }
            },
          ),
        ]);

        expect(output, contains('class RootApiWrapper'));
        expect(output, isNot(contains('extension RootApiWrapper')));
        expect(output, isNot(contains('rootExtMethod')));
        expect(output, isNot(contains('ExtDepWrapper')));
      },
      timeout: const Timeout(Duration(minutes: 5)),
    );

    test(
      'Extension.isIncluded = true emits extension and stubs excluded target',
      () async {
        final output = await generateFiltered('explicit_extension.swift', [
          Visitor(
            extension: (e) {
              if (e.extendedType.name == 'ExcludedTarget') {
                e.isIncluded = true;
              }
            },
          ),
        ]);

        expect(output, contains('class ExcludedTargetWrapper'));
        expect(output, contains('This wrapper is a stub.'));
        expect(output, contains('extension ExcludedTargetWrapper'));
        expect(output, contains('excludedExtMethod'));
        expect(output, contains('class ExtDepWrapper'));
      },
      timeout: const Timeout(Duration(minutes: 5)),
    );
  });
}
