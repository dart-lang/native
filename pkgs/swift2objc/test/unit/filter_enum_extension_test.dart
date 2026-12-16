// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

// Tests for enum and extension filtering (issue #3931).

import 'dart:io';

import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:swift2objc/src/ast/ast.dart';
import 'package:swift2objc/src/context.dart';
import 'package:swift2objc/src/transformer/transformer.dart';
import 'package:swift2objc/swift2objc.dart';
import 'package:test/test.dart';

import '../utils.dart';

ClassDeclaration _makeClass(
  String name, {
  List<PropertyDeclaration> properties = const [],
  List<MethodDeclaration> methods = const [],
  List<InitializerDeclaration> initializers = const [],
  List<InnerNestableDeclaration> nestedDeclarations = const [],
}) => ClassDeclaration(
  id: 'c:$name',
  name: name,
  source: null,
  availability: const [],
  properties: properties,
  methods: methods,
  initializers: initializers,
  nestedDeclarations: nestedDeclarations,
);

StructDeclaration _makeStruct(
  String name, {
  List<PropertyDeclaration> properties = const [],
  List<MethodDeclaration> methods = const [],
  List<InitializerDeclaration> initializers = const [],
}) => StructDeclaration(
  id: 's:$name',
  name: name,
  source: null,
  availability: const [],
  properties: properties,
  methods: methods,
  initializers: initializers,
);

EnumDeclaration _makeEnum(
  String name, {
  List<EnumCaseDeclaration> cases = const [],
  List<PropertyDeclaration> properties = const [],
  List<MethodDeclaration> methods = const [],
  List<InitializerDeclaration> initializers = const [],
}) => EnumDeclaration(
  id: 'e:$name',
  name: name,
  source: null,
  availability: const [],
  cases: cases,
  properties: properties,
  methods: methods,
  initializers: initializers,
);

EnumCaseDeclaration _makeEnumCase(
  String id,
  String name, {
  List<EnumCaseParam> params = const [],
}) => EnumCaseDeclaration(
  id: id,
  name: name,
  source: null,
  availability: const [],
  params: params,
);

PropertyDeclaration _makeProp(
  String id,
  String name,
  ReferredType type, {
  bool isExtensionMember = false,
}) => PropertyDeclaration(
  id: id,
  name: name,
  source: null,
  availability: const [],
  type: type,
  hasExplicitGetter: true,
  isExtensionMember: isExtensionMember,
);

MethodDeclaration _makeMethod(
  String id,
  String name,
  ReferredType returnType, {
  List<Parameter> params = const [],
  bool isExtensionMember = false,
}) => MethodDeclaration(
  id: id,
  name: name,
  source: null,
  availability: const [],
  returnType: returnType,
  params: params,
  isExtensionMember: isExtensionMember,
);

InitializerDeclaration _makeInit(
  String id, {
  List<Parameter> params = const [],
  bool isExtensionMember = false,
}) => InitializerDeclaration(
  id: id,
  source: null,
  availability: const [],
  params: params,
  hasObjCAnnotation: false,
  isOverriding: false,
  throws: false,
  async: false,
  isFailable: false,
  isExtensionMember: isExtensionMember,
);

ExtensionDeclaration _makeExtension(
  Declaration target, {
  List<PropertyDeclaration> properties = const [],
  List<MethodDeclaration> methods = const [],
  List<InitializerDeclaration> initializers = const [],
}) => ExtensionDeclaration(
  id: '${target.id}:ext',
  name: target.name,
  source: null,
  availability: const [],
  extendedType: target.asDeclaredType,
  properties: properties,
  methods: methods,
  initializers: initializers,
);

void main() {
  final context = Context(Logger.root);

  group('stubbed enum filtering', () {
    test(
      'stubbed enum does not leak cases, members, or transitive dependencies',
      () {
        final casePayload = _makeClass('CasePayload');
        final methodOnlyDep = _makeClass('MethodOnlyDep');
        final propOnlyDep = _makeClass('PropOnlyDep');
        final initOnlyDep = _makeClass('InitOnlyDep');

        final excludedEnum = _makeEnum(
          'ExcludedEnum',
          cases: [
            _makeEnumCase('e:ExcludedEnum:plain', 'plain'),
            _makeEnumCase(
              'e:ExcludedEnum:withPayload',
              'withPayload',
              params: [
                EnumCaseParam(name: 'value', type: casePayload.asDeclaredType),
              ],
            ),
          ],
          methods: [
            _makeMethod(
              'e:ExcludedEnum:m',
              'getDep',
              methodOnlyDep.asDeclaredType,
            ),
          ],
          properties: [
            _makeProp(
              'e:ExcludedEnum:p',
              'depProp',
              propOnlyDep.asDeclaredType,
            ),
          ],
          initializers: [
            _makeInit(
              'e:ExcludedEnum:init',
              params: [
                Parameter(name: 'dep', type: initOnlyDep.asDeclaredType),
              ],
            ),
          ],
        );

        final includedClass = _makeClass(
          'IncludedClass',
          properties: [
            _makeProp(
              'c:IncludedClass:enumProp',
              'enumProp',
              excludedEnum.asDeclaredType,
            ),
          ],
        );

        final result = transform(context, [
          includedClass,
          excludedEnum,
          casePayload,
          methodOnlyDep,
          propOnlyDep,
          initOnlyDep,
        ], filter: (d) => d.name == 'IncludedClass');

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
        final deepHidden = _makeClass('DeepHidden');
        final payloadClass = _makeClass(
          'PayloadClass',
          properties: [
            _makeProp(
              'c:PayloadClass:hidden',
              'hidden',
              deepHidden.asDeclaredType,
            ),
          ],
        );
        final payloadEnumDep = _makeClass('PayloadEnumDep');
        final payloadEnum = _makeEnum(
          'PayloadEnum',
          cases: [
            _makeEnumCase(
              'e:PayloadEnum:nested',
              'nested',
              params: [
                EnumCaseParam(name: 'dep', type: payloadEnumDep.asDeclaredType),
              ],
            ),
          ],
        );

        final includedEnum = _makeEnum(
          'IncludedEnum',
          cases: [
            _makeEnumCase('e:IncludedEnum:empty', 'empty'),
            _makeEnumCase(
              'e:IncludedEnum:withClass',
              'withClass',
              params: [
                EnumCaseParam(name: 'item', type: payloadClass.asDeclaredType),
              ],
            ),
            _makeEnumCase(
              'e:IncludedEnum:withEnum',
              'withEnum',
              params: [
                EnumCaseParam(name: 'sub', type: payloadEnum.asDeclaredType),
              ],
            ),
          ],
          methods: [_makeMethod('e:IncludedEnum:fn', 'helper', intType)],
          properties: [_makeProp('e:IncludedEnum:prop', 'code', intType)],
        );

        final result = transform(context, [
          includedEnum,
          payloadClass,
          deepHidden,
          payloadEnum,
          payloadEnumDep,
        ], filter: (d) => d.name == 'IncludedEnum');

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
      final extDep = _makeClass('ExtDep');
      final excludedClass = _makeClass('ExcludedClass');
      final excludedStruct = _makeStruct('ExcludedStruct');
      final excludedEnum = _makeEnum('ExcludedEnum');
      final includedClass = _makeClass('IncludedClass');

      final classExt = _makeExtension(
        excludedClass,
        methods: [
          _makeMethod(
            'c:ExcludedClass:extMethod',
            'extMethod',
            extDep.asDeclaredType,
            isExtensionMember: true,
          ),
        ],
      );
      final structExt = _makeExtension(
        excludedStruct,
        properties: [
          _makeProp(
            's:ExcludedStruct:extProp',
            'extProp',
            extDep.asDeclaredType,
            isExtensionMember: true,
          ),
        ],
      );
      final enumExt = _makeExtension(
        excludedEnum,
        methods: [
          _makeMethod(
            'e:ExcludedEnum:extMethod',
            'extEnumMethod',
            extDep.asDeclaredType,
            isExtensionMember: true,
          ),
        ],
      );

      final result = transform(context, [
        classExt,
        structExt,
        enumExt,
        excludedClass,
        excludedStruct,
        excludedEnum,
        extDep,
        includedClass,
      ], filter: (d) => d.name == 'IncludedClass');

      expect(result.whereType<ExtensionDeclaration>(), isEmpty);
      expect(
        result.whereType<ClassDeclaration>().map((c) => c.name),
        equals(['IncludedClassWrapper']),
      );
    });

    test('extension on stubbed class, struct, and enum does not leak', () {
      final extDep = _makeClass('ExtDep');
      final stubbedClass = _makeClass('StubbedClass');
      final stubbedStruct = _makeStruct('StubbedStruct');
      final stubbedEnum = _makeEnum('StubbedEnum');

      final classExt = _makeExtension(
        stubbedClass,
        methods: [
          _makeMethod(
            'c:StubbedClass:extMethod',
            'extMethod',
            extDep.asDeclaredType,
            isExtensionMember: true,
          ),
        ],
      );
      final structExt = _makeExtension(
        stubbedStruct,
        properties: [
          _makeProp(
            's:StubbedStruct:extProp',
            'extProp',
            extDep.asDeclaredType,
            isExtensionMember: true,
          ),
        ],
      );
      final enumExt = _makeExtension(
        stubbedEnum,
        methods: [
          _makeMethod(
            'e:StubbedEnum:extMethod',
            'extEnumMethod',
            extDep.asDeclaredType,
            isExtensionMember: true,
          ),
        ],
      );

      final includedClass = _makeClass(
        'IncludedClass',
        properties: [
          _makeProp('c:IncludedClass:c', 'c', stubbedClass.asDeclaredType),
          _makeProp('c:IncludedClass:s', 's', stubbedStruct.asDeclaredType),
          _makeProp('c:IncludedClass:e', 'e', stubbedEnum.asDeclaredType),
        ],
      );

      final result = transform(context, [
        includedClass,
        stubbedClass,
        classExt,
        stubbedStruct,
        structExt,
        stubbedEnum,
        enumExt,
        extDep,
      ], filter: (d) => d.name == 'IncludedClass');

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
        final deepHidden = _makeClass('DeepHidden');
        final extDep = _makeClass(
          'ExtDep',
          properties: [
            _makeProp('c:ExtDep:hidden', 'hidden', deepHidden.asDeclaredType),
          ],
        );
        final includedClass = _makeClass('IncludedClass');
        final classExt = _makeExtension(
          includedClass,
          methods: [
            _makeMethod(
              'c:IncludedClass:extMethod',
              'extMethod',
              extDep.asDeclaredType,
              isExtensionMember: true,
            ),
          ],
        );

        // Put ExtensionDeclaration before IncludedClass to verify order
        // independence.
        final result = transform(context, [
          classExt,
          includedClass,
          extDep,
          deepHidden,
        ], filter: (d) => d.name == 'IncludedClass');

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
        final extDep = _makeClass('ExtDep');
        final inner = _makeClass('Inner');
        final outer = _makeClass('Outer', nestedDeclarations: [inner]);
        inner.nestingParent = outer;

        final innerExt = _makeExtension(
          inner,
          methods: [
            _makeMethod(
              'c:Outer:Inner:extMethod',
              'nestedExtMethod',
              extDep.asDeclaredType,
              isExtensionMember: true,
            ),
          ],
        );

        final result = transform(context, [
          innerExt,
          outer,
          extDep,
        ], filter: (d) => d.name == 'Inner');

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
        final extDep = _makeClass('ExtDep');
        final includedEnum = _makeEnum(
          'IncludedEnum',
          cases: [_makeEnumCase('e:IncludedEnum:only', 'only')],
        );
        final enumExt = _makeExtension(
          includedEnum,
          methods: [
            _makeMethod(
              'e:IncludedEnum:extMethod',
              'extEnumMethod',
              extDep.asDeclaredType,
              isExtensionMember: true,
            ),
          ],
        );

        final result = transform(context, [
          enumExt,
          includedEnum,
          extDep,
        ], filter: (d) => d.name == 'IncludedEnum');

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
      bool Function(Declaration) include,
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
        include: include,
      ).generate(logger: Logger.root);
      await expectValidSwift([inputFile, outputFile]);
      return File(outputFile).readAsStringSync();
    }

    test('stubbed enum and stubbed/excluded extensions do not leak', () async {
      final output = await generateFiltered(
        'root_only.swift',
        (d) => d.name == 'RootApi',
      );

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
      final output = await generateFiltered(
        'enum_only.swift',
        (d) => d.name == 'FilteredEnum',
      );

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
      final output = await generateFiltered(
        'nested_only.swift',
        (d) => d.name == 'NestedApi',
      );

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
  });
}
