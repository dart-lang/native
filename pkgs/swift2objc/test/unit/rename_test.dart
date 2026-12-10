// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

@TestOn('mac-os')
library;

import 'dart:io';

import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:swift2objc/src/ast/_core/interfaces/declaration.dart';
import 'package:swift2objc/src/ast/_core/shared/parameter.dart';
import 'package:swift2objc/src/ast/declarations/compounds/class_declaration.dart';
import 'package:swift2objc/src/ast/declarations/compounds/extension_declaration.dart';
import 'package:swift2objc/src/ast/declarations/compounds/members/method_declaration.dart';
import 'package:swift2objc/src/context.dart';
import 'package:swift2objc/src/generator/generator.dart';
import 'package:swift2objc/src/transformer/transform.dart';
import 'package:swift2objc/swift2objc.dart';
import 'package:test/test.dart';

import '../utils.dart';

Future<({String code, Swift2ObjCResult result, String objcHeader})>
_generateAndVerify(
  String swiftSource,
  List<Visitor> visitors, {
  bool emitObjCHeader = false,
}) async {
  final tempDir = Directory.systemTemp.createTempSync('swift2objc_rename_');
  addTearDown(() => tempDir.deleteSync(recursive: true));

  final inputFile = p.join(tempDir.path, 'input.swift');
  final outputFile = p.join(tempDir.path, 'output.swift');
  File(inputFile).writeAsStringSync(swiftSource);

  final result = await Swift2ObjCGenerator(
    inputs: [
      FilesInputConfig(files: [Uri.file(inputFile)]),
    ],
    outputFile: Uri.file(outputFile),
    tempDir: tempDir.uri,
    visitors: visitors,
  ).generate(logger: Logger.detached('test')..level = Level.OFF);

  final code = File(outputFile).readAsStringSync();
  await expectValidSwift([inputFile, outputFile]);

  var objcHeader = '';
  if (emitObjCHeader) {
    final headerPath = p.join(tempDir.path, 'output.h');
    final proc = await Process.run('swiftc', [
      inputFile,
      outputFile,
      '-parse-as-library',
      '-module-name',
      'TestMod',
      '-emit-objc-header',
      '-emit-objc-header-path',
      headerPath,
      '-typecheck',
    ]);
    expect(proc.exitCode, 0, reason: '${proc.stdout}\n${proc.stderr}');
    objcHeader = File(headerPath).readAsStringSync();
  }

  return (code: code, result: result, objcHeader: objcHeader);
}

void main() {
  group('Renaming and Swift2ObjCResult metadata', () {
    test(
      'compounds: custom rename, originalName collision, stubs, nested',
      () async {
        const source = '''
import Foundation

public class ExcludedOther {}
public class StubDep {}
public class CustomStubDep {}

public class Greeter {
  public var dep: StubDep
  public var customDep: CustomStubDep
  public init(dep: StubDep, customDep: CustomStubDep) {
    self.dep = dep
    self.customDep = customDep
  }
}

public struct Point {
  public var x: Int
  public var y: Int
}

public class ClashTarget {
  public var v: Int = 0
}

public class Outer {
  public class InnerFull {
    public var n: Int = 1
  }
  public class InnerStub {
    public var m: Int = 2
  }
  public var stubRef: InnerStub = InnerStub()
}
''';

        final (:code, :result, :objcHeader) = await _generateAndVerify(source, [
          Visitor(
            swiftClass: (node) {
              switch (node.originalName) {
                case 'Greeter':
                  node.isIncluded = true;
                  node.name = 'CustomGreeter';
                case 'StubDep':
                  node.name = node.originalName;
                case 'CustomStubDep':
                  node.name = 'RenamedStubDep';
                case 'ClashTarget':
                  node.isIncluded = true;
                  node.name = 'ExcludedOther';
                case 'Outer':
                  node.isIncluded = true;
                  node.name = node.originalName;
                case 'InnerFull':
                  node.isIncluded = true;
                  node.name = node.originalName;
                case 'InnerStub':
                  node.name = 'CustomInnerStub';
              }
            },
            struct: (node) {
              if (node.originalName == 'Point') {
                node.isIncluded = true;
                node.name = node.originalName;
              }
            },
          ),
        ], emitObjCHeader: true);

        // No @objc(CustomName) on wrapper classes.
        expect(code, isNot(contains('@objc(')));
        expect(code, contains('@objc public class CustomGreeter: NSObject'));
        expect(code, contains('@objc public class PointWrapper: NSObject'));
        expect(
          code,
          contains('@objc public class ClashTargetWrapper: NSObject'),
        );
        expect(code, contains('@objc public class StubDepWrapper: NSObject'));
        expect(code, contains('@objc public class RenamedStubDep: NSObject'));
        expect(code, contains('@objc public class OuterWrapper: NSObject'));
        expect(code, contains('@objc public class InnerFullWrapper: NSObject'));
        expect(code, contains('@objc public class CustomInnerStub: NSObject'));

        final byObjC = {for (final c in result.classes) c.objCName: c};
        expect(byObjC.keys, {
          'CustomGreeter',
          'PointWrapper',
          'ClashTargetWrapper',
          'StubDepWrapper',
          'RenamedStubDep',
          'OuterWrapper',
          'InnerFullWrapper',
          'CustomInnerStub',
        });

        expect(byObjC['CustomGreeter']!.dartName, 'CustomGreeter');
        expect(byObjC['CustomGreeter']!.isStub, isFalse);

        expect(byObjC['PointWrapper']!.dartName, 'Point');
        expect(byObjC['PointWrapper']!.isStub, isFalse);

        expect(byObjC['ClashTargetWrapper']!.dartName, 'ExcludedOther');
        expect(byObjC['ClashTargetWrapper']!.isStub, isFalse);

        expect(byObjC['StubDepWrapper']!.dartName, 'StubDep');
        expect(byObjC['StubDepWrapper']!.isStub, isTrue);

        expect(byObjC['RenamedStubDep']!.dartName, 'RenamedStubDep');
        expect(byObjC['RenamedStubDep']!.isStub, isTrue);

        expect(byObjC['OuterWrapper']!.dartName, 'Outer');
        expect(byObjC['OuterWrapper']!.isStub, isFalse);

        expect(byObjC['InnerFullWrapper']!.dartName, 'InnerFull');
        expect(byObjC['InnerFullWrapper']!.isStub, isFalse);

        expect(byObjC['CustomInnerStub']!.dartName, 'CustomInnerStub');
        expect(byObjC['CustomInnerStub']!.isStub, isTrue);

        // Every reported objCName matches an emitted @interface in the header.
        for (final c in result.classes) {
          expect(objcHeader, contains('@interface ${c.objCName} : NSObject'));
        }
      },
    );

    test('methods, operators, throwing/async, static, extensions', () async {
      const source = '''
import Foundation

infix operator ***: MultiplicationPrecedence

public struct Vec {
  public var x: Double
  public init(x: Double) { self.x = x }
  public func scale(by factor: Double) -> Vec { Vec(x: x * factor) }
  public static func zero() -> Vec { Vec(x: 0) }
  public func risky() throws -> Int { Int(x) }
  public func load() async -> Double { x }
  public func hash() -> Int { 42 }
  public static func + (lhs: Vec, rhs: Vec) -> Vec { Vec(x: lhs.x + rhs.x) }
  public static func *** (lhs: Vec, rhs: Vec) -> Double { lhs.x * rhs.x }
}

public extension Vec {
  func extCompute(val: Int) -> Int { val + Int(x) }
}
''';

      String? defaultPlusName;
      String? defaultCustomOpName;
      final (:code, :result, :objcHeader) = await _generateAndVerify(source, [
        Visitor(
          struct: (node) {
            node.isIncluded = true;
            node.name = 'CustomVec';
          },
          method: (node) {
            if (node.originalName == '+') {
              defaultPlusName = node.name;
              node.name = 'plusVec';
              node.params[0].name = 'left';
            } else if (node.originalName == '***') {
              defaultCustomOpName = node.name;
              node.name = 'dotVec';
            } else if (node.originalName == 'scale') {
              node.name = 'multiplyBy';
              node.params[0].name = 'multiplier';
            } else if (node.originalName == 'zero') {
              node.name = 'origin';
            } else if (node.originalName == 'risky') {
              node.name = 'riskyRenamed';
            } else if (node.originalName == 'load') {
              node.name = 'loadRenamed';
            } else if (node.originalName == 'hash') {
              node.name = 'customHash';
            } else if (node.originalName == 'extCompute') {
              node.name = 'extRenamed';
              node.params[0].name = 'input';
            }
          },
        ),
      ]);

      expect(defaultPlusName, 'add');
      expect(defaultCustomOpName, 'operatorOverload');

      expect(
        code,
        contains('public func multiplyBy(multiplier factor: Double)'),
      );
      expect(code, contains('wrappedInstance.scale(by: factor)'));
      expect(code, contains('static public func origin()'));
      expect(code, contains('Vec.zero()'));
      expect(code, contains('public func riskyRenamed() throws -> IntWrapper'));
      expect(code, contains('try wrappedInstance.risky()'));
      expect(code, contains('public func loadRenamed() async -> Double'));
      expect(code, contains('await wrappedInstance.load()'));
      expect(code, contains('public func customHash() -> Int'));
      expect(code, contains('wrappedInstance.hash()'));
      expect(
        code,
        contains('static public func plusVec(left: CustomVec, rhs: CustomVec)'),
      );
      expect(code, contains('left.wrappedInstance + rhs.wrappedInstance'));
      expect(
        code,
        contains('static public func dotVec(lhs: CustomVec, rhs: CustomVec)'),
      );
      expect(code, contains('lhs.wrappedInstance *** rhs.wrappedInstance'));
      expect(code, contains('@objc extension CustomVec'));
      expect(code, contains('public func extRenamed(input: Int) -> Int'));
      expect(code, contains('wrappedInstance.extCompute(val: input)'));

      expect(result.extensionTargetObjCNames, {'CustomVec'});
      final byObjC = {for (final c in result.classes) c.objCName: c};
      expect(byObjC.keys, containsAll(['CustomVec', 'IntWrapper']));
      expect(byObjC['IntWrapper']!.isStub, isFalse);
      expect(byObjC['IntWrapper']!.dartName, 'IntWrapper');
    });

    test('properties: plain, static, throwing, async, extension', () async {
      const source = '''
import Foundation

public class Config {
  public var count: Int = 0
  public static var sharedCount: Int = 1
  public var riskyValue: Int {
    get throws { count }
  }
  public var asyncValue: Int {
    get async { count }
  }
}

public extension Config {
  var doubled: Int { count * 2 }
}
''';

      final (:code, :result, :objcHeader) = await _generateAndVerify(source, [
        Visitor(
          swiftClass: (node) => node.isIncluded = true,
          property: (node) {
            switch (node.originalName) {
              case 'count':
                node.name = 'itemCount';
              case 'sharedCount':
                node.name = 'globalCount';
              case 'riskyValue':
                node.name = 'fetchRisky';
              case 'asyncValue':
                node.name = 'fetchAsync';
              case 'doubled':
                node.name = 'twiceCount';
            }
          },
        ),
      ]);

      expect(code, contains('@objc public var itemCount: Int'));
      expect(code, contains('wrappedInstance.count'));
      expect(code, contains('wrappedInstance.count = newValue'));
      expect(code, contains('@objc static public var globalCount: Int'));
      expect(code, contains('Config.sharedCount'));
      expect(
        code,
        contains('@objc public func fetchRisky() throws -> IntWrapper'),
      );
      expect(code, contains('try wrappedInstance.riskyValue'));
      expect(code, contains('@objc public func fetchAsync() async -> Int'));
      expect(code, contains('await wrappedInstance.asyncValue'));
      expect(code, contains('@objc public var twiceCount: Int'));
      expect(code, contains('wrappedInstance.doubled'));
      expect(result.extensionTargetObjCNames, {'ConfigWrapper'});
    });

    test(
      'enum cases: plain and associated values with param renames',
      () async {
        const source = '''
import Foundation

public enum ResultKind {
  case empty
  case pair(first: Int, String)
}
''';

        final (:code, :result, :objcHeader) = await _generateAndVerify(source, [
          Visitor(
            enumClass: (node) {
              node.isIncluded = true;
              node.name = node.originalName;
            },
            enumCase: (node) {
              if (node.originalName == 'empty') {
                node.name = 'noneCase';
              } else if (node.originalName == 'pair') {
                node.name = 'makePair';
                node.params[0].name = 'primary';
                node.params[1].name = 'label';
              }
            },
          ),
        ]);

        expect(
          code,
          contains('@objc static public var noneCase: ResultKindWrapper'),
        );
        expect(code, contains('ResultKindWrapper(ResultKind.empty)'));
        expect(
          code,
          contains(
            '@objc static public func makePair(primary: Int, label: String)',
          ),
        );
        expect(code, contains('ResultKind.pair(first: primary, label)'));

        final meta = result.classes.singleWhere(
          (c) => c.objCName == 'ResultKindWrapper',
        );
        expect(meta.dartName, 'ResultKind');
        expect(meta.isStub, isFalse);
      },
    );

    test('initializers: async direct rename and sync memberRenames', () async {
      const source = '''
import Foundation

public class Thing {
  public init() {}
  public init(x: Int) {}
  public init(_ a: Int, b: Int) throws {}
  public init(from source: String) {}
  public init(asyncVal: Int) async {}
}

public struct ExtStruct {
  public var v: Int
}

public extension ExtStruct {
  init(extVal: Int) {
    self.v = extVal
  }
}
''';

      String? defaultAsyncInitName;
      final (:code, :result, :objcHeader) = await _generateAndVerify(source, [
        Visitor(
          swiftClass: (node) => node.isIncluded = true,
          struct: (node) => node.isIncluded = true,
          initializer: (node) {
            if (node.isAsync) {
              defaultAsyncInitName = node.name;
              node.name = 'createAsync';
              node.params[0].name = 'value';
            } else if (node.params.isEmpty) {
              node.name = 'createDefault';
            } else if (node.params.first.originalName == 'x') {
              node.name = 'fromX';
              node.params[0].name = 'xVal';
            } else if (node.throws) {
              node.name = 'createThrowing';
            } else if (node.params.first.originalName == 'from') {
              node.name = 'fromSource';
            } else if (node.params.first.originalName == 'extVal') {
              node.name = 'fromExt';
            }
          },
        ),
      ], emitObjCHeader: true);

      expect(defaultAsyncInitName, 'initWrapper');
      expect(
        code,
        contains(
          '@objc static public func createAsync(value: Int) async -> '
          'ThingWrapper',
        ),
      );
      expect(code, contains('await Thing(asyncVal: value)'));
      expect(code, contains('@objc public init(xVal: Int)'));
      expect(code, contains('Thing(x: xVal)'));

      final thingMeta = result.classes.singleWhere(
        (c) => c.objCName == 'ThingWrapper',
      );
      expect(thingMeta.memberRenames, {
        'init': 'createDefault',
        'initWithXVal:': 'fromX',
        'init:b:error:': 'createThrowing',
        'initFrom:': 'fromSource',
      });

      final extStructMeta = result.classes.singleWhere(
        (c) => c.objCName == 'ExtStructWrapper',
      );
      expect(extStructMeta.memberRenames, {'initWithExtVal:': 'fromExt'});

      // Verify swiftc actually emitted these exact ObjC selectors.
      expect(objcHeader, contains('- (nonnull instancetype)init '));
      expect(objcHeader, contains('- (nonnull instancetype)initWithXVal:'));
      expect(
        objcHeader,
        contains(
          '- (nullable instancetype)init:(NSInteger)a b:(NSInteger)b error:',
        ),
      );
      expect(objcHeader, contains('- (nonnull instancetype)initFrom:'));
      expect(objcHeader, contains('- (nonnull instancetype)initWithExtVal:'));
    });

    test(
      'globals: distinct renames and originalName self-recursion guard',
      () async {
        const source = '''
import Foundation

public let customConst: Int = 1
private var _backing: Int = 2
public var mutableGlobal: Int {
  get { _backing }
  set { _backing = newValue }
}
public let constGlobal: Int = 3
public var throwingGlobal: Int {
  get throws { 4 }
}
public func customFunc(a: Int) -> Int { a }
public func sameNameFunc(x: Int, _ y: Int) -> Int { x + y }
public func sameNameThrowing() throws -> Int { 5 }
public func sameNameAsync(val: Int) async -> Int { val }
''';

        final (:code, :result, :objcHeader) = await _generateAndVerify(source, [
          Visitor(
            func: (node) {
              node.isIncluded = true;
              if (node.originalName == 'customFunc') {
                node.name = 'renamedCustomFunc';
              } else {
                node.name = node.originalName;
              }
            },
            global: (node) {
              node.isIncluded = true;
              if (node.originalName == 'customConst') {
                node.name = 'renamedCustomConst';
              } else {
                node.name = node.originalName;
              }
            },
          ),
        ], emitObjCHeader: true);

        // Distinct renames emitted directly on GlobalsWrapper.
        expect(
          code,
          contains('@objc static public var renamedCustomConst: Int'),
        );
        expect(
          code,
          contains('@objc static public func renamedCustomFunc(a: Int) -> Int'),
        );

        // Self-recursion guard keeps *Wrapper names in Swift.
        expect(
          code,
          contains('@objc static public var mutableGlobalWrapper: Int'),
        );
        expect(
          code,
          contains('@objc static public var constGlobalWrapper: Int'),
        );
        expect(
          code,
          contains(
            '@objc static public func throwingGlobalWrapper() throws -> '
            'IntWrapper',
          ),
        );
        expect(
          code,
          contains(
            '@objc static public func sameNameFuncWrapper(x: Int, _ y: Int) -> '
            'Int',
          ),
        );
        expect(
          code,
          contains(
            '@objc static public func sameNameThrowingWrapper() throws -> '
            'IntWrapper',
          ),
        );
        expect(
          code,
          contains(
            '@objc static public func sameNameAsyncWrapper(val: Int) async -> '
            'Int',
          ),
        );

        final globalsMeta = result.classes.singleWhere(
          (c) => c.objCName == 'GlobalsWrapper',
        );
        expect(globalsMeta.isStub, isFalse);
        expect(globalsMeta.dartName, 'GlobalsWrapper');
        expect(globalsMeta.memberRenames, {
          'mutableGlobalWrapper': 'mutableGlobal',
          'constGlobalWrapper': 'constGlobal',
          'throwingGlobalWrapperAndReturnError:': 'throwingGlobal',
          'sameNameFuncWrapperWithX::': 'sameNameFunc',
          'sameNameThrowingWrapperAndReturnError:': 'sameNameThrowing',
          'sameNameAsyncWrapperWithVal:completionHandler:': 'sameNameAsync',
        });

        // Verify swiftc emitted every selector recorded in memberRenames.
        expect(objcHeader, contains('+ (NSInteger)mutableGlobalWrapper'));
        expect(objcHeader, contains('+ (NSInteger)constGlobalWrapper'));
        expect(
          objcHeader,
          contains(
            '+ (IntWrapper * _Nullable)throwingGlobalWrapperAndReturnError:',
          ),
        );
        expect(
          objcHeader,
          contains(
            '+ (NSInteger)sameNameFuncWrapperWithX:(NSInteger)x :(NSInteger)y',
          ),
        );
        expect(
          objcHeader,
          contains(
            '+ (IntWrapper * _Nullable)sameNameThrowingWrapperAndReturnError:',
          ),
        );
        expect(
          objcHeader,
          contains(
            '+ (void)sameNameAsyncWrapperWithVal:(NSInteger)val '
            'completionHandler:',
          ),
        );
      },
    );

    test(
      'parameters: label renames, unlabeled, local collision fix, tuples',
      () async {
        const source = '''
import Foundation

public struct Box {
  public var v: Int
  public init?(instance: Int) {
    self.v = instance
  }
  public func makeBox(result: Int) -> Box {
    Box(instance: result)!
  }
  public func takeParams(a: Int, _ b: Int, c: Int) -> (Int, String) {
    (a + b + c, "ok")
  }
}
''';

        final (:code, :result, :objcHeader) = await _generateAndVerify(source, [
          Visitor(
            struct: (node) => node.isIncluded = true,
            method: (node) {
              if (node.originalName == 'takeParams') {
                // Labeled -> unlabeled, unlabeled -> labeled matching internal,
                // labeled -> duplicate external label.
                node.params[0].name = '';
                node.params[1].name = 'b';
                node.params[2].name = 'b';
              }
            },
          ),
        ]);

        // Parameter named `result` does not get clobbered by local `result`.
        expect(
          code,
          contains('let result1 = wrappedInstance.makeBox(result: result)'),
        );
        expect(code, contains('return BoxWrapper(result1)'));

        // Parameter named `instance` is not clobbered by local `instance`.
        expect(code, contains('if let instance1 = Box(instance: instance)'));
        expect(code, contains('wrappedInstance = instance1'));

        // Parameter label renames & duplicate local name disambiguation.
        expect(
          code,
          contains('public func takeParams(_ a: Int, b: Int, b b1: Int)'),
        );
        expect(code, contains('wrappedInstance.takeParams(a: a, b, c: b1)'));

        // Tuple wrapper appears in Swift2ObjCResult.classes.
        final byObjC = {for (final c in result.classes) c.objCName: c};
        expect(byObjC.keys, containsAll(['BoxWrapper', 'Tuple_Int_String']));
        expect(byObjC['Tuple_Int_String']!.isStub, isFalse);
        expect(byObjC['Tuple_Int_String']!.dartName, 'Tuple_Int_String');
      },
    );

    test(
      'wrapper fallback name avoids colliding with excluded top-level decl',
      () async {
        const source = '''
import Foundation

public class Foo {
  public var value: Int = 1
}

public class FooWrapper {
  public var other: Int = 2
}
''';

        final (:code, :result, :objcHeader) = await _generateAndVerify(source, [
          Visitor(
            swiftClass: (node) {
              if (node.originalName == 'Foo') {
                node.isIncluded = true;
              }
            },
          ),
        ], emitObjCHeader: true);

        expect(code, contains('@objc public class FooWrapper1: NSObject'));
        final meta = result.classes.single;
        expect(meta.objCName, 'FooWrapper1');
        expect(meta.dartName, 'FooWrapper');
        expect(meta.isStub, isFalse);
        expect(objcHeader, contains('@interface FooWrapper1 : NSObject'));
      },
    );

    test(
      'globals renamed to another existing global avoid cross-global shadowing',
      () async {
        const source = '''
import Foundation

public func foo(x: Int) -> Int { x + 1 }
public func baz(x: Int) -> Int { x * 2 }
private var _firstBacking: Int = 10
public var firstVar: Int {
  get { _firstBacking }
  set { _firstBacking = newValue }
}
public var secondVar: Int = 20
''';

        final (:code, :result, :objcHeader) = await _generateAndVerify(source, [
          Visitor(
            func: (node) {
              if (node.originalName == 'foo') {
                node.isIncluded = true;
                node.name = 'baz';
              }
            },
            global: (node) {
              if (node.originalName == 'firstVar') {
                node.isIncluded = true;
                node.name = 'secondVar';
              }
            },
          ),
        ], emitObjCHeader: true);

        expect(
          code,
          contains('@objc static public func fooWrapper(x: Int) -> Int'),
        );
        expect(code, contains('return foo(x: x)'));
        expect(code, contains('@objc static public var firstVarWrapper: Int'));
        expect(code, contains('firstVar = newValue'));

        final globalsMeta = result.classes.singleWhere(
          (c) => c.objCName == 'GlobalsWrapper',
        );
        expect(globalsMeta.memberRenames, {
          'fooWrapperWithX:': 'baz',
          'firstVarWrapper': 'secondVar',
        });
        expect(
          objcHeader,
          contains('+ (NSInteger)fooWrapperWithX:(NSInteger)x'),
        );
        expect(objcHeader, contains('+ (NSInteger)firstVarWrapper'));
      },
    );

    test(
      'initializer memberRenames match swiftc selectors for prepositions and '
      'non-prepositions',
      () async {
        const source = '''
import Foundation

public class SelectorProbe {
  public init(without x: Int) {}
  public init(over x: Int) {}
  public init(like x: Int) {}
  public init(using x: Int) {}
  public init(given x: Int) {}
  public init(matching x: Int) {}
  public init(including x: Int) {}
  public init(from x: Int) {}
  public init(with x: Int) {}
}
''';

        final (:code, :result, :objcHeader) = await _generateAndVerify(source, [
          Visitor(
            swiftClass: (node) => node.isIncluded = true,
            initializer: (node) {
              node.name = 'make_${node.params.single.originalName}';
            },
          ),
        ], emitObjCHeader: true);

        final meta = result.classes.singleWhere(
          (c) => c.objCName == 'SelectorProbeWrapper',
        );
        expect(meta.memberRenames, {
          'initWithWithout:': 'make_without',
          'initWithOver:': 'make_over',
          'initWithLike:': 'make_like',
          'initUsing:': 'make_using',
          'initGiven:': 'make_given',
          'initMatching:': 'make_matching',
          'initIncluding:': 'make_including',
          'initFrom:': 'make_from',
          'initWith:': 'make_with',
        });

        for (final selector in meta.memberRenames.keys) {
          expect(
            objcHeader,
            contains('- (nonnull instancetype)$selector'),
            reason: 'Expected swiftc header to contain selector $selector',
          );
        }
      },
    );

    test(
      'multiple extensions on the same type disambiguate operator names',
      () async {
        // The symbolgraph parser currently merges extension members per target
        // type, so construct two separate ExtensionDeclarations directly to
        // exercise cross-extension operator naming via shared extensionNamers.
        final vecDecl = ClassDeclaration(
          id: 'c:Vec',
          name: 'Vec',
          source: null,
          availability: const [],
          isIncluded: true,
        );
        final otherDecl = ClassDeclaration(
          id: 'c:Other',
          name: 'Other',
          source: null,
          availability: const [],
          isIncluded: true,
        );
        final ext1 = ExtensionDeclaration(
          id: 'c:Vec_ext1',
          name: 'Vec',
          source: null,
          availability: const [],
          extendedType: vecDecl.asDeclaredType,
          isIncluded: true,
          methods: [
            MethodDeclaration(
              id: 'c:Vec_ext1_plus',
              name: '+',
              source: null,
              availability: const [],
              returnType: vecDecl.asDeclaredType,
              params: [
                Parameter(name: 'lhs', type: vecDecl.asDeclaredType),
                Parameter(name: 'rhs', type: vecDecl.asDeclaredType),
              ],
              isStatic: true,
              isOperator: true,
              isExtensionMember: true,
            ),
          ],
        );
        final ext2 = ExtensionDeclaration(
          id: 'c:Vec_ext2',
          name: 'Vec',
          source: null,
          availability: const [],
          extendedType: vecDecl.asDeclaredType,
          isIncluded: true,
          methods: [
            MethodDeclaration(
              id: 'c:Vec_ext2_plus',
              name: '+',
              source: null,
              availability: const [],
              returnType: vecDecl.asDeclaredType,
              params: [
                Parameter(name: 'lhs', type: vecDecl.asDeclaredType),
                Parameter(name: 'rhs', type: otherDecl.asDeclaredType),
              ],
              isStatic: true,
              isOperator: true,
              isExtensionMember: true,
            ),
          ],
        );

        final (transformed, result) = transform(
          Context(Logger.detached('test')..level = Level.OFF),
          [vecDecl, otherDecl, ext1, ext2],
        );

        final transformedExts = transformed
            .whereType<ExtensionDeclaration>()
            .toList();
        expect(transformedExts, hasLength(2));
        expect(
          transformedExts.expand((e) => e.methods).map((m) => m.name).toList(),
          ['add', 'add1'],
        );
        expect(result.extensionTargetObjCNames, {'VecWrapper'});

        final generatedCode = generate(
          transformed,
          importedModuleNames: ['Foundation'],
        );
        expect(generatedCode, contains('static public func add('));
        expect(generatedCode, contains('static public func add1('));

        final tempDir = Directory.systemTemp.createTempSync(
          'swift2objc_ext_op_',
        );
        addTearDown(() => tempDir.deleteSync(recursive: true));
        final inputFile = p.join(tempDir.path, 'input.swift');
        final outputFile = p.join(tempDir.path, 'output.swift');
        File(inputFile).writeAsStringSync('''
import Foundation

public class Vec {
  public init() {}
}
public class Other {
  public init() {}
}
public extension Vec {
  static func + (lhs: Vec, rhs: Vec) -> Vec { Vec() }
}
public extension Vec {
  static func + (lhs: Vec, rhs: Other) -> Vec { Vec() }
}
''');
        File(outputFile).writeAsStringSync(generatedCode);
        await expectValidSwift([inputFile, outputFile]);
      },
    );
  });
}
