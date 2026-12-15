// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:convert';
import 'dart:io';

import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:swift2objc/src/ast/ast.dart';
import 'package:swift2objc/src/context.dart';
import 'package:swift2objc/src/transformer/transformer.dart';
import 'package:swift2objc/swift2objc.dart';
import 'package:test/test.dart';

import '../utils.dart';

final _unconditionallyUnavailable = AvailabilityInfo(
  domain: '*',
  unavailable: true,
  introduced: null,
  deprecated: null,
  obsoleted: null,
);

final _iosUnavailable = AvailabilityInfo(
  domain: 'iOS',
  unavailable: true,
  introduced: null,
  deprecated: null,
  obsoleted: null,
);

final _wildcardDeprecated = AvailabilityInfo(
  domain: '*',
  unavailable: false,
  introduced: null,
  deprecated: AvailabilityVersion(major: 1, minor: 0, patch: null),
  obsoleted: null,
);

ClassDeclaration _makeClass(
  String name, {
  List<AvailabilityInfo> availability = const [],
  List<PropertyDeclaration> properties = const [],
  List<MethodDeclaration> methods = const [],
  List<InitializerDeclaration> initializers = const [],
  List<InnerNestableDeclaration> nestedDeclarations = const [],
}) => ClassDeclaration(
  id: 'c:$name',
  name: name,
  source: null,
  availability: availability,
  properties: properties,
  methods: methods,
  initializers: initializers,
  nestedDeclarations: nestedDeclarations,
);

StructDeclaration _makeStruct(
  String name, {
  List<AvailabilityInfo> availability = const [],
  List<PropertyDeclaration> properties = const [],
  List<InitializerDeclaration> initializers = const [],
}) => StructDeclaration(
  id: 's:$name',
  name: name,
  source: null,
  availability: availability,
  properties: properties,
  initializers: initializers,
);

EnumDeclaration _makeEnum(
  String name, {
  List<AvailabilityInfo> availability = const [],
  List<EnumCaseDeclaration> cases = const [],
  List<PropertyDeclaration> properties = const [],
  List<MethodDeclaration> methods = const [],
  List<InnerNestableDeclaration> nestedDeclarations = const [],
}) => EnumDeclaration(
  id: 'e:$name',
  name: name,
  source: null,
  availability: availability,
  cases: cases,
  properties: properties,
  methods: methods,
  initializers: [],
  nestedDeclarations: nestedDeclarations,
);

EnumCaseDeclaration _makeEnumCase(
  String id,
  String name, {
  List<AvailabilityInfo> availability = const [],
  List<EnumCaseParam> params = const [],
}) => EnumCaseDeclaration(
  id: id,
  name: name,
  source: null,
  availability: availability,
  params: params,
);

PropertyDeclaration _makeProp(
  String id,
  String name,
  ReferredType type, {
  List<AvailabilityInfo> availability = const [],
  bool hasExplicitGetter = true,
}) => PropertyDeclaration(
  id: id,
  name: name,
  source: null,
  availability: availability,
  type: type,
  hasSetter: !hasExplicitGetter,
  hasExplicitGetter: hasExplicitGetter,
);

MethodDeclaration _makeMethod(
  String id,
  String name,
  ReferredType returnType, {
  List<AvailabilityInfo> availability = const [],
  bool isExtensionMember = false,
}) => MethodDeclaration(
  id: id,
  name: name,
  source: null,
  availability: availability,
  returnType: returnType,
  params: [],
  isExtensionMember: isExtensionMember,
);

InitializerDeclaration _makeInit(
  String id, {
  List<AvailabilityInfo> availability = const [],
  List<Parameter> params = const [],
}) => InitializerDeclaration(
  id: id,
  source: null,
  availability: availability,
  params: params,
  hasObjCAnnotation: false,
  isOverriding: false,
  throws: false,
  async: false,
  isFailable: false,
);

ExtensionDeclaration _makeExtension(
  Declaration target, {
  List<AvailabilityInfo> availability = const [],
  List<MethodDeclaration> methods = const [],
}) => ExtensionDeclaration(
  id: '${target.id}:ext',
  name: target.name,
  source: null,
  availability: availability,
  extendedType: target.asDeclaredType,
  methods: methods,
);

void main() {
  final context = Context(Logger.root);

  group('AvailabilityInfo.isUnconditionallyUnavailable', () {
    test('returns true only when same entry has domain * and unavailable', () {
      expect(_unconditionallyUnavailable.isUnconditionallyUnavailable, isTrue);
      expect(_iosUnavailable.isUnconditionallyUnavailable, isFalse);
      expect(_wildcardDeprecated.isUnconditionallyUnavailable, isFalse);

      final mixedClass = _makeClass(
        'Mixed',
        availability: [_wildcardDeprecated, _iosUnavailable],
      );
      expect(mixedClass.isUnconditionallyUnavailable, isFalse);
    });
  });

  group('unconditionally unavailable filtering', () {
    test(
      'drops unavailable top-level declarations and their transitive deps',
      () {
        final depFromClass = _makeClass('DepFromClass');
        final depFromStruct = _makeClass('DepFromStruct');
        final depFromEnum = _makeClass('DepFromEnum');
        final depFromFunc = _makeClass('DepFromFunc');
        final depFromVar = _makeClass('DepFromVar');
        final depFromExt = _makeClass('DepFromExt');

        final availableClass = _makeClass('AvailableClass');
        final unavailClass = _makeClass(
          'UnavailClass',
          availability: [_unconditionallyUnavailable],
          methods: [
            _makeMethod('c:UnavailClass:m', 'm', depFromClass.asDeclaredType),
          ],
        );
        final unavailStruct = _makeStruct(
          'UnavailStruct',
          availability: [_unconditionallyUnavailable],
          properties: [
            _makeProp('s:UnavailStruct:p', 'p', depFromStruct.asDeclaredType),
          ],
        );
        final unavailEnum = _makeEnum(
          'UnavailEnum',
          availability: [_unconditionallyUnavailable],
          cases: [
            _makeEnumCase(
              'e:UnavailEnum:c',
              'c',
              params: [
                EnumCaseParam(name: 'v', type: depFromEnum.asDeclaredType),
              ],
            ),
          ],
        );
        final unavailFunc = GlobalFunctionDeclaration(
          id: 'f:unavailFunc',
          name: 'unavailFunc',
          source: null,
          availability: [_unconditionallyUnavailable],
          params: [],
          returnType: depFromFunc.asDeclaredType,
        );
        final unavailVar = GlobalVariableDeclaration(
          id: 'v:unavailVar',
          name: 'unavailVar',
          source: null,
          availability: [_unconditionallyUnavailable],
          type: depFromVar.asDeclaredType,
          isConstant: true,
          throws: false,
          async: false,
        );
        final unavailExt = _makeExtension(
          availableClass,
          availability: [_unconditionallyUnavailable],
          methods: [
            _makeMethod(
              'c:AvailableClass:extM',
              'extM',
              depFromExt.asDeclaredType,
              isExtensionMember: true,
            ),
          ],
        );

        final result = transform(context, [
          availableClass,
          unavailClass,
          unavailStruct,
          unavailEnum,
          unavailFunc,
          unavailVar,
          unavailExt,
          depFromClass,
          depFromStruct,
          depFromEnum,
          depFromFunc,
          depFromVar,
          depFromExt,
        ], filter: (d) => !d.name.startsWith('DepFrom'));

        expect(result.whereType<ExtensionDeclaration>(), isEmpty);
        expect(
          result.whereType<ClassDeclaration>().map((c) => c.name),
          equals(['AvailableClassWrapper']),
        );
      },
    );

    test(
      'prunes unavailable members and nested types without pulling in deps',
      () {
        final methodDep = _makeClass('MethodDep');
        final propDep = _makeClass('PropDep');
        final initDep = _makeClass('InitDep');
        final caseDep = _makeClass('CaseDep');
        final nestedDep = _makeClass('NestedDep');
        final extDep = _makeClass('ExtDep');

        final unavailNested = _makeClass(
          'UnavailNested',
          availability: [_unconditionallyUnavailable],
          methods: [
            _makeMethod('c:UnavailNested:m', 'm', nestedDep.asDeclaredType),
          ],
        );
        final availNested = _makeClass(
          'AvailNested',
          methods: [
            _makeMethod(
              'c:AvailNested:bad',
              'bad',
              nestedDep.asDeclaredType,
              availability: [_unconditionallyUnavailable],
            ),
            _makeMethod('c:AvailNested:good', 'good', intType),
          ],
        );

        final hostClass = _makeClass(
          'HostClass',
          methods: [
            _makeMethod(
              'c:HostClass:unavailMethod',
              'unavailMethod',
              methodDep.asDeclaredType,
              availability: [_unconditionallyUnavailable],
            ),
            _makeMethod('c:HostClass:availMethod', 'availMethod', intType),
          ],
          properties: [
            _makeProp(
              'c:HostClass:unavailProp',
              'unavailProp',
              propDep.asDeclaredType,
              availability: [_unconditionallyUnavailable],
            ),
            _makeProp('c:HostClass:availProp', 'availProp', intType),
          ],
          initializers: [
            _makeInit(
              'c:HostClass:unavailInit',
              availability: [_unconditionallyUnavailable],
              params: [Parameter(name: 'd', type: initDep.asDeclaredType)],
            ),
            _makeInit('c:HostClass:availInit'),
          ],
          nestedDeclarations: [unavailNested, availNested],
        );
        unavailNested.nestingParent = hostClass;
        availNested.nestingParent = hostClass;

        final enumUnavailNested = _makeClass(
          'EnumUnavailNested',
          availability: [_unconditionallyUnavailable],
          methods: [
            _makeMethod(
              'e:HostEnum:EnumUnavailNested:m',
              'm',
              nestedDep.asDeclaredType,
            ),
          ],
        );
        final enumAvailNested = _makeClass('EnumAvailNested');

        final hostEnum = _makeEnum(
          'HostEnum',
          cases: [
            _makeEnumCase('e:HostEnum:goodCase', 'goodCase'),
            _makeEnumCase(
              'e:HostEnum:badCase',
              'badCase',
              availability: [_unconditionallyUnavailable],
              params: [EnumCaseParam(name: 'd', type: caseDep.asDeclaredType)],
            ),
          ],
          methods: [
            _makeMethod(
              'e:HostEnum:unavailEnumMethod',
              'unavailEnumMethod',
              methodDep.asDeclaredType,
              availability: [_unconditionallyUnavailable],
            ),
            _makeMethod(
              'e:HostEnum:availEnumMethod',
              'availEnumMethod',
              intType,
            ),
          ],
          properties: [
            _makeProp(
              'e:HostEnum:unavailEnumProp',
              'unavailEnumProp',
              propDep.asDeclaredType,
              availability: [_unconditionallyUnavailable],
            ),
            _makeProp('e:HostEnum:availEnumProp', 'availEnumProp', intType),
          ],
          nestedDeclarations: [enumUnavailNested, enumAvailNested],
        );
        enumUnavailNested.nestingParent = hostEnum;
        enumAvailNested.nestingParent = hostEnum;

        final hostExt = _makeExtension(
          hostClass,
          methods: [
            _makeMethod(
              'c:HostClass:badExt',
              'badExt',
              extDep.asDeclaredType,
              availability: [_unconditionallyUnavailable],
              isExtensionMember: true,
            ),
            _makeMethod(
              'c:HostClass:goodExt',
              'goodExt',
              intType,
              isExtensionMember: true,
            ),
          ],
        );

        final result = transform(context, [
          hostClass,
          hostEnum,
          hostExt,
          methodDep,
          propDep,
          initDep,
          caseDep,
          nestedDep,
          extDep,
        ], filter: (d) => !d.name.endsWith('Dep'));

        final classes = result.whereType<ClassDeclaration>().toList();
        expect(
          classes.map((c) => c.name),
          unorderedEquals(['HostClassWrapper', 'HostEnumWrapper']),
        );

        final hostWrapper = classes.singleWhere(
          (c) => c.name == 'HostClassWrapper',
        );
        expect(hostWrapper.methods.map((m) => m.name), equals(['availMethod']));
        expect(
          hostWrapper.properties.map((p) => p.name),
          equals(['availProp']),
        );
        expect(hostWrapper.initializers, hasLength(1));
        expect(hostWrapper.initializers.single.params, isEmpty);
        expect(hostWrapper.nestedDeclarations, hasLength(1));
        final nestedWrapper =
            hostWrapper.nestedDeclarations.single as ClassDeclaration;
        expect(nestedWrapper.name, equals('AvailNestedWrapper'));
        expect(nestedWrapper.methods.map((m) => m.name), equals(['good']));

        final enumWrapper = classes.singleWhere(
          (c) => c.name == 'HostEnumWrapper',
        );
        expect(
          enumWrapper.properties.map((p) => p.name),
          unorderedEquals(['goodCase', 'availEnumProp']),
        );
        expect(
          enumWrapper.methods.map((m) => m.name),
          equals(['availEnumMethod']),
        );
        expect(enumWrapper.nestedDeclarations, hasLength(1));
        expect(
          (enumWrapper.nestedDeclarations.single as ClassDeclaration).name,
          equals('EnumAvailNestedWrapper'),
        );

        final extensions = result.whereType<ExtensionDeclaration>().toList();
        expect(extensions, hasLength(1));
        expect(
          extensions.single.methods.map((m) => m.name),
          equals(['goodExt']),
        );
      },
    );

    test(
      'struct with explicit unavailable init does not synthesize implicit init',
      () {
        final struct = _makeStruct(
          'NoMemberwise',
          properties: [
            _makeProp(
              's:NoMemberwise:a',
              'a',
              intType,
              hasExplicitGetter: false,
            ),
          ],
          initializers: [
            _makeInit(
              's:NoMemberwise:init',
              availability: [_unconditionallyUnavailable],
              params: [Parameter(name: 'a', type: intType)],
            ),
          ],
        );

        final result =
            transform(context, [struct], filter: (_) => true).single
                as ClassDeclaration;

        expect(result.initializers, isEmpty);
        expect(result.properties.map((p) => p.name), equals(['a']));
      },
    );

    test(
      'preserves mixed wildcard+platform availability, platform unavailable, '
      'and wildcard deprecated declarations',
      () {
        final mixed = _makeClass(
          'MixedAvail',
          availability: [_wildcardDeprecated, _iosUnavailable],
        );
        final iosUnavail = _makeClass(
          'IosUnavail',
          availability: [_iosUnavailable],
        );
        final deprecated = _makeClass(
          'WildcardDeprecated',
          availability: [_wildcardDeprecated],
        );

        final result = transform(context, [
          mixed,
          iosUnavail,
          deprecated,
        ], filter: (_) => true);

        expect(
          result.whereType<ClassDeclaration>().map((c) => c.name),
          unorderedEquals([
            'MixedAvailWrapper',
            'IosUnavailWrapper',
            'WildcardDeprecatedWrapper',
          ]),
        );
      },
    );

    test('extension targeting an unavailable class does not resurrect it', () {
      final unavailClass = _makeClass(
        'UnavailTarget',
        availability: [_unconditionallyUnavailable],
      );
      final normalExtOnUnavail = _makeExtension(
        unavailClass,
        methods: [
          _makeMethod(
            'c:UnavailTarget:m',
            'm',
            intType,
            isExtensionMember: true,
          ),
        ],
      );

      final result = transform(context, [
        normalExtOnUnavail,
        unavailClass,
      ], filter: (_) => true);

      expect(result, isEmpty);
    });

    test('drops available nested type inside an unavailable outer class', () {
      final inner = _makeClass('Inner');
      final outer = _makeClass(
        'Outer',
        availability: [_unconditionallyUnavailable],
        nestedDeclarations: [inner],
      );
      inner.nestingParent = outer;

      final result = transform(context, [outer], filter: (_) => true);

      expect(result, isEmpty);
    });

    test('extension targeting available nested type inside unavailable outer '
        'class does not resurrect either', () {
      final extDep = _makeClass('ExtDep');
      final inner = _makeClass('Inner');
      final outer = _makeClass(
        'Outer',
        availability: [_unconditionallyUnavailable],
        nestedDeclarations: [inner],
      );
      inner.nestingParent = outer;

      final extOnInner = _makeExtension(
        inner,
        methods: [
          _makeMethod(
            'c:Outer:Inner:extM',
            'extM',
            extDep.asDeclaredType,
            isExtensionMember: true,
          ),
        ],
      );

      final result = transform(context, [
        extOnInner,
        outer,
        extDep,
      ], filter: (d) => d != extDep);

      expect(result, isEmpty);
    });
  });

  group('end-to-end Swift unavailable filtering', testOn: 'mac-os', () {
    late Directory tempDir;

    const swiftSource = '''
import Foundation

@available(*, unavailable)
public class UnavailClass {
  public init() {}
  public class NestedInUnavail {
    public init() {}
  }
}

@available(*, unavailable, message: "No longer exists")
public struct UnavailStruct {
  public var x: Int
}

@available(*, unavailable, message: "Removed")
public enum UnavailEnum {
  case gone
}

@available(*, unavailable)
public func unavailGlobalFunc() -> Int { return 1 }

@available(*, unavailable)
public var unavailGlobalVar: Int { return 1 }

@available(*, deprecated, message: "Still usable")
public func deprecatedGlobalFunc() -> Int { return 42 }

@available(iOS, unavailable)
@available(macOS, introduced: 10.15)
public class MacOnlyClass {
  public init() {}
  public func macValue() -> Int { return 7 }
}

public class HostClass {
  public init() {}

  @available(*, unavailable)
  public init(unavailArg: Int) {}

  @available(*, unavailable, message: "use availProp")
  public var unavailProp: Int { return 1 }

  @available(*, unavailable)
  public static var unavailStaticProp: Int = 1

  public var availProp: Int = 2

  @available(*, unavailable)
  public func unavailMethod() -> Int { return 1 }

  @available(*, unavailable)
  public static func unavailStaticMethod() -> Int { return 1 }

  public func availMethod() -> Int { return 3 }

  @available(*, unavailable)
  public class UnavailNested {
    public init() {}
  }

  public class AvailNested {
    public init() {}

    @available(*, unavailable)
    public func unavailNestedMethod() -> Int { return 1 }

    public func availNestedMethod() -> Int { return 4 }
  }
}

@available(*, unavailable)
public extension HostClass {
  func methodInUnavailExt() -> Int { return 1 }
}

public extension HostClass {
  @available(*, unavailable)
  func unavailMethodInNormalExt() -> Int { return 1 }

  func availMethodInNormalExt() -> Int { return 5 }
}

public enum HostEnum {
  case goodCase
  case goodPayload(Int)

  @available(*, unavailable)
  case badCase

  @available(*, unavailable, message: "removed")
  case badPayload(Int)
}

public struct StructWithUnavailInit {
  public var a: Int

  @available(*, unavailable)
  public init(a: Int) {
    self.a = a
  }
}

public struct StructWithUnavailComputedProp {
  public var a: Int

  @available(*, unavailable)
  public var computedUnavail: Int { return 1 }

  @available(*, unavailable)
  public static var staticUnavail: Int = 1
}
''';

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync(
        'swift2objc_filter_unavailable_',
      );
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('filters unavailable symbols present in symbolgraph JSON and compiles '
        'cleanly', () async {
      // swiftc -emit-symbol-graph omits @available(*, unavailable) symbols in
      // user Swift files, while Apple SDK symbolgraphs (e.g. Foundation)
      // include entries with {"domain": "*", "isUnconditionallyUnavailable":
      // true}. Generate a real symbolgraph without the unavailable markers,
      // inject them into the JSON, run Swift2ObjCGenerator via
      // JsonFileInputConfig, and compile the output against real Swift where
      // those symbols are genuinely @available(*, unavailable).
      final strictInputFile = p.join(tempDir.path, 'strict_input.swift');
      File(strictInputFile).writeAsStringSync(swiftSource);

      final unannotatedSwift = swiftSource.replaceAll(
        RegExp(r'@available\(\*, unavailable[^\)]*\)\n'),
        '',
      );
      final unannotatedFile = p.join(tempDir.path, 'unannotated.swift');
      File(unannotatedFile).writeAsStringSync(unannotatedSwift);

      final extractDir = Directory(p.join(tempDir.path, 'extract'))
        ..createSync();
      final extractResult = await Process.run('swiftc', [
        unannotatedFile,
        '-emit-module',
        '-emit-symbol-graph',
        '-emit-symbol-graph-dir',
        extractDir.path,
        '-module-name',
        'unavail_json_test',
      ], workingDirectory: extractDir.path);
      expect(
        extractResult.exitCode,
        0,
        reason: '${extractResult.stdout}\n${extractResult.stderr}',
      );

      final jsonFile = File(
        p.join(extractDir.path, 'unavail_json_test.symbols.json'),
      );
      final sg =
          jsonDecode(jsonFile.readAsStringSync()) as Map<String, Object?>;
      (sg['module'] as Map<String, Object?>)['name'] = 'Foundation';

      const unavailableNames = {
        'UnavailClass',
        'UnavailStruct',
        'UnavailEnum',
        'unavailGlobalFunc',
        'unavailGlobalVar',
        'unavailProp',
        'unavailStaticProp',
        'unavailMethod',
        'unavailStaticMethod',
        'UnavailNested',
        'unavailNestedMethod',
        'methodInUnavailExt',
        'unavailMethodInNormalExt',
        'badCase',
        'badPayload',
        'computedUnavail',
        'staticUnavail',
      };
      const unavailableTitles = {'init(unavailArg:)', 'init(a:)'};

      var markedCount = 0;
      for (final symbol in sg['symbols'] as List<Object?>) {
        final map = symbol as Map<String, Object?>;
        final pathComponents = (map['pathComponents'] as List<Object?>)
            .cast<String>();
        final title = (map['names'] as Map<String, Object?>)['title'] as String;
        final baseName = pathComponents.last.split('(').first;
        final isUnavailable =
            unavailableNames.contains(baseName) ||
            unavailableTitles.contains(title);
        if (isUnavailable) {
          map['availability'] = [
            {'domain': '*', 'isUnconditionallyUnavailable': true},
          ];
          markedCount++;
        }
      }
      expect(markedCount, greaterThanOrEqualTo(unavailableNames.length + 2));

      final mutatedJsonFile = File(p.join(tempDir.path, 'mutated.symbols.json'))
        ..writeAsStringSync(jsonEncode(sg));
      final outputFile = p.join(tempDir.path, 'json_output.swift');
      final workDir = Directory(p.join(tempDir.path, 'json_work'))
        ..createSync();

      final severeLogs = <LogRecord>[];
      final logger = Logger.detached('filter_unavailable_json_test')
        ..level = Level.ALL;
      logger.onRecord.listen((record) {
        if (record.level >= Level.SEVERE) {
          severeLogs.add(record);
        }
      });

      await Swift2ObjCGenerator(
        inputs: [JsonFileInputConfig(jsonFile: mutatedJsonFile.uri)],
        outputFile: Uri.file(outputFile),
        tempDir: workDir.uri,
      ).generate(logger: logger);

      expect(severeLogs, isEmpty);

      await expectValidSwift([strictInputFile, outputFile]);
      final output = File(outputFile).readAsStringSync();

      for (final name in unavailableNames) {
        expect(output, isNot(contains(name)));
      }
      expect(output, isNot(contains('NestedInUnavail')));
      expect(output, isNot(contains('unavailArg')));
      expect(output, isNot(contains('@available(*, unavailable)')));

      // Struct whose ONLY explicit init is @available(*, unavailable) must
      // not synthesize a bogus memberwise init.
      expect(output, contains('class StructWithUnavailInitWrapper'));
      expect(output, isNot(contains('StructWithUnavailInit(a:')));

      // Struct with unavailable computed/static props still synthesizes its
      // valid memberwise init for stored property `a`.
      expect(output, contains('class StructWithUnavailComputedPropWrapper'));
      expect(output, contains('StructWithUnavailComputedProp(a: a)'));

      // Available, deprecated, and platform-specific declarations survive.
      expect(output, contains('deprecatedGlobalFunc'));
      expect(output, contains('class MacOnlyClassWrapper'));
      expect(output, contains('@available(iOS, unavailable)'));
      expect(output, contains('@available(macOS, introduced: 10.15)'));
      expect(output, contains('availProp'));
      expect(output, contains('availMethod'));
      expect(output, contains('class AvailNestedWrapper'));
      expect(output, contains('availNestedMethod'));
      expect(output, contains('availMethodInNormalExt'));
      expect(output, contains('goodCase'));
      expect(output, contains('goodPayload'));
    }, timeout: const Timeout(Duration(minutes: 5)));
  });
}
