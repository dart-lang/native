// Copyright (c) 2021, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:async';
import 'dart:io';

import 'package:ffigen/src/code_generator.dart';
import 'package:ffigen/src/config_provider/config.dart';
import 'package:ffigen/src/config_provider/public_ast.dart' as public_ast;
import 'package:ffigen/src/context.dart';
import 'package:ffigen/src/header_parser/parser.dart';
import 'package:meta/meta.dart';
import 'package:path/path.dart' as path;
import 'package:test/test.dart';

import '../test_utils.dart';

void main() {
  const licenseHeader = '''
// Copyright (c) 2023, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.
''';

  Context makeContext({Output? output, List<public_ast.Visitor>? visitors}) =>
      testContext(
        FfiGenerator(
          output:
              output ??
              Output(
                dart: DartOutput(path: Uri.file('unused')),
                style: const DynamicLibraryBindings(wrapperName: 'Bindings'),
              ),
          visitors:
              visitors ??
              [
                public_ast.Visitor(
                  func: (node) => node.isIncluded = true,
                  struct: (node) => node.isIncluded = true,
                  union: (node) => node.isIncluded = true,
                  enumClass: (node) => node.isIncluded = true,
                  global: (node) => node.isIncluded = true,
                  macroConstant: (node) => node.isIncluded = true,
                  typealias: (node) => node.isIncluded = .always,
                ),
              ],
        ),
      );

  group('code_generator: ', () {
    @isTestGroup
    void withAndWithoutNative(
      String description,
      FutureOr<void> Function(bool) runTest,
    ) {
      group(description, () {
        test('without Native', () => runTest(false));
        test('with Native', () => runTest(true));
      });
    }

    withAndWithoutNative('Function Binding (primitives, pointers)', (
      loadFromNativeAsset,
    ) async {
      final nativeContext = makeContext(
        output: Output(
          dart: DartOutput(path: Uri.file('unused')),
          style: loadFromNativeAsset
              ? const NativeExternalBindings(assetId: 'test')
              : const DynamicLibraryBindings(wrapperName: 'Bindings'),
        ),
      );
      final library = Library(
        context: nativeContext,
        header: licenseHeader,
        bindings: transformBindings([
          Func(
            loadFromNativeAsset: loadFromNativeAsset,
            name: 'noParam',
            dartDoc: 'Just a test function\nheres another line',
            returnType: NativeType(SupportedNativeType.int32),
          ),
          Func(
            loadFromNativeAsset: loadFromNativeAsset,
            name: 'withPrimitiveParam',
            parameters: [
              Parameter(
                name: 'a',
                type: NativeType(SupportedNativeType.int32),
                objCConsumed: false,
              ),
              Parameter(
                name: 'b',
                type: NativeType(SupportedNativeType.uint8),
                objCConsumed: false,
              ),
            ],
            returnType: NativeType(SupportedNativeType.char),
          ),
          Func(
            loadFromNativeAsset: loadFromNativeAsset,
            name: 'withPointerParam',
            parameters: [
              Parameter(
                name: 'a',
                type: PointerType(NativeType(SupportedNativeType.int32)),
                objCConsumed: false,
              ),
              Parameter(
                name: 'b',
                type: PointerType(
                  PointerType(NativeType(SupportedNativeType.uint8)),
                ),
                objCConsumed: false,
              ),
            ],
            returnType: PointerType(NativeType(SupportedNativeType.double)),
          ),
          Func(
            loadFromNativeAsset: loadFromNativeAsset,
            isLeaf: true,
            name: 'leafFunc',
            dartDoc: 'A function with isLeaf: true',
            parameters: [
              Parameter(
                name: 'a',
                type: NativeType(SupportedNativeType.int32),
                objCConsumed: false,
              ),
            ],
            returnType: NativeType(SupportedNativeType.int32),
          ),
        ], nativeContext),
      );

      await _matchLib(
        library,
        loadFromNativeAsset ? 'function_ffiNative' : 'function',
      );
    });

    test('Struct Binding (primitives, pointers)', () async {
      final context = makeContext();
      final library = Library(
        context: context,
        header: licenseHeader,
        bindings: transformBindings([
          Struct(
            context: context,
            name: 'NoMember',
            dartDoc: 'Just a test struct\nheres another line',
          ),
          Struct(
            context: context,
            name: 'WithPrimitiveMember',
            members: [
              CompoundMember(
                name: 'a',
                type: NativeType(SupportedNativeType.int32),
              ),
              CompoundMember(
                name: 'b',
                type: NativeType(SupportedNativeType.double),
              ),
              CompoundMember(
                name: 'c',
                type: NativeType(SupportedNativeType.char),
              ),
            ],
          ),
          Struct(
            context: context,
            name: 'WithPointerMember',
            members: [
              CompoundMember(
                name: 'a',
                type: PointerType(NativeType(SupportedNativeType.int32)),
              ),
              CompoundMember(
                name: 'b',
                type: PointerType(
                  PointerType(NativeType(SupportedNativeType.double)),
                ),
              ),
              CompoundMember(
                name: 'c',
                type: NativeType(SupportedNativeType.char),
              ),
            ],
          ),
          Struct(
            context: context,
            name: 'WithIntPtrUintPtr',
            members: [
              CompoundMember(
                name: 'a',
                type: PointerType(NativeType(SupportedNativeType.uintPtr)),
              ),
              CompoundMember(
                name: 'b',
                type: PointerType(
                  PointerType(NativeType(SupportedNativeType.intPtr)),
                ),
              ),
            ],
          ),
        ], context),
      );

      await _matchLib(library, 'struct');
    });

    test('Struct allocate helper name collisions', () async {
      final context = makeContext();
      final library = Library(
        context: context,
        header: licenseHeader,
        bindings: transformBindings([
          Struct(
            context: context,
            name: 'CollisionStruct',
            members: [
              CompoundMember(
                name: 'allocator',
                type: NativeType(SupportedNativeType.int32),
              ),
              CompoundMember(
                name: 'allocate',
                type: NativeType(SupportedNativeType.int32),
              ),
            ],
          ),
        ], context),
      );

      await _matchLib(library, 'struct_allocate_collision');
    });

    test('Function and Struct Binding (pointer to Struct)', () async {
      final context = makeContext();
      final structSome = Struct(
        context: context,
        name: 'SomeStruct',
        members: [
          CompoundMember(
            name: 'a',
            type: NativeType(SupportedNativeType.int32),
          ),
          CompoundMember(
            name: 'b',
            type: NativeType(SupportedNativeType.double),
          ),
          CompoundMember(name: 'c', type: NativeType(SupportedNativeType.char)),
        ],
      );
      final library = Library(
        context: context,
        header: licenseHeader,
        bindings: transformBindings([
          structSome,
          Func(
            name: 'someFunc',
            parameters: [
              Parameter(
                name: 'some',
                type: PointerType(PointerType(structSome)),
                objCConsumed: false,
              ),
            ],
            returnType: PointerType(structSome),
          ),
        ], context),
      );

      await _matchLib(library, 'function_n_struct');
    });

    withAndWithoutNative('global (primitives, pointers, pointer to struct)', (
      loadFromNativeAsset,
    ) async {
      final nativeContext = makeContext(
        output: Output(
          dart: DartOutput(path: Uri.file('unused')),
          style: loadFromNativeAsset
              ? const NativeExternalBindings(assetId: 'test')
              : const DynamicLibraryBindings(wrapperName: 'Bindings'),
        ),
      );

      final structSome = Struct(context: nativeContext, name: 'Some');
      final emptyGlobalStruct = Struct(
        context: nativeContext,
        name: 'EmptyStruct',
      );

      final library = Library(
        context: nativeContext,
        header: licenseHeader,
        bindings: transformBindings([
          Global(
            loadFromNativeAsset: loadFromNativeAsset,
            name: 'test1',
            type: NativeType(SupportedNativeType.int32),
          ),
          Global(
            loadFromNativeAsset: loadFromNativeAsset,
            name: 'test2',
            type: PointerType(NativeType(SupportedNativeType.float)),
            constant: true,
          ),
          Global(
            loadFromNativeAsset: loadFromNativeAsset,
            name: 'test3',
            type: ConstantArray(
              10,
              NativeType(SupportedNativeType.float),
              useArrayType: loadFromNativeAsset,
            ),
            constant: true,
          ),
          structSome,
          Global(
            loadFromNativeAsset: loadFromNativeAsset,
            name: 'test5',
            type: PointerType(structSome),
          ),
          emptyGlobalStruct,
          Global(
            loadFromNativeAsset: loadFromNativeAsset,
            name: 'globalStruct',
            type: emptyGlobalStruct,
          ),
        ], nativeContext),
      );
      await _matchLib(
        library,
        loadFromNativeAsset ? 'global_native' : 'global',
      );
    });

    withAndWithoutNative('global with C++ linkage', (
      loadFromNativeAsset,
    ) async {
      final nativeContext = makeContext(
        output: Output(
          dart: DartOutput(path: Uri.file('unused')),
          style: loadFromNativeAsset
              ? const NativeExternalBindings(assetId: 'test')
              : const DynamicLibraryBindings(wrapperName: 'Bindings'),
        ),
      );

      final library = Library(
        context: nativeContext,
        header: licenseHeader,
        bindings: transformBindings([
          Global(
            loadFromNativeAsset: loadFromNativeAsset,
            name: 'cppCounter',
            type: NativeType(SupportedNativeType.int32),
            hasCppLinkage: true,
            exposeSymbolAddress: true,
          ),
          Global(
            loadFromNativeAsset: loadFromNativeAsset,
            name: 'cppTable',
            type: ConstantArray(
              4,
              NativeType(SupportedNativeType.float),
              useArrayType: false,
            ),
            constant: true,
            hasCppLinkage: true,
          ),
        ], nativeContext),
      );
      await _matchLib(
        library,
        loadFromNativeAsset
            ? 'global_cpp_linkage_native'
            : 'global_cpp_linkage',
      );
    });

    test('constant', () async {
      final context = makeContext();
      final library = Library(
        context: context,
        header: '$licenseHeader\n',
        bindings: transformBindings([
          MacroConstant(name: 'test1', rawType: 'int', rawValue: '20'),
          MacroConstant(name: 'test2', rawType: 'double', rawValue: '20.0'),
        ], context),
      );
      await _matchLib(library, 'constant');
    });

    test('const global', () {
      final context = makeContext();
      final library = Library(
        context: context,
        header: '$licenseHeader\n',
        bindings: transformBindings([
          Global(
            name: 'test1',
            type: NativeType(SupportedNativeType.int32),
            constant: true,
            constantValue: const ConstantValue(type: 'int', value: '20'),
          ),
          Global(
            name: 'test2',
            type: NativeType(SupportedNativeType.double),
            constant: true,
            constantValue: const ConstantValue(type: 'double', value: '20.0'),
          ),
        ], context),
      );
      final output = library.generate();
      expect(output, contains('const int test1 = 20;'));
      expect(output, contains('const double test2 = 20.0;'));
    });

    withAndWithoutNative('const global with symbol address exposed', (
      loadFromNativeAsset,
    ) {
      final context = makeContext(
        output: Output(
          dart: DartOutput(path: Uri.file('unused')),
          style: loadFromNativeAsset
              ? const NativeExternalBindings(assetId: 'test')
              : const DynamicLibraryBindings(wrapperName: 'Bindings'),
        ),
      );
      final g = Global(
        loadFromNativeAsset: loadFromNativeAsset,
        name: 'constWithAddress',
        type: NativeType(SupportedNativeType.int32),
        constant: true,
        constantValue: const ConstantValue(type: 'int', value: '42'),
        exposeSymbolAddress: true,
      );
      expect(g.isConst, isFalse);
      final library = Library(
        context: context,
        bindings: transformBindings([g], context),
      );
      final output = library.generate();
      if (loadFromNativeAsset) {
        expect(output, contains('@ffi.Native<ffi.Int32>()'));
        expect(output, contains('external final int constWithAddress;'));
        expect(output, contains('const addresses = _SymbolAddresses();'));
        expect(
          output,
          contains(
            'ffi.Pointer<ffi.Int32> get constWithAddress => '
            'ffi.Native.addressOf(self.constWithAddress);',
          ),
        );
      } else {
        expect(output, contains("lookup<ffi.Int32>('constWithAddress')"));
        expect(output, contains('int get constWithAddress =>'));
        expect(output, isNot(contains('set constWithAddress')));
        expect(
          output,
          contains('late final addresses = _SymbolAddresses(this);'),
        );
        expect(
          output,
          contains(
            'ffi.Pointer<ffi.Int32> get constWithAddress => '
            '_library._constWithAddress;',
          ),
        );
      }
    });

    withAndWithoutNative(
      'wrapped func and global with symbol address exposed',
      (loadFromNativeAsset) {
        final nativeContext = makeContext(
          output: Output(
            dart: DartOutput(path: Uri.file('unused')),
            style: loadFromNativeAsset
                ? const NativeExternalBindings(assetId: 'test')
                : const DynamicLibraryBindings(wrapperName: 'Bindings'),
          ),
        );
        final enumClass = EnumClass(
          context: nativeContext,
          name: 'MyEnum',
          enumConstants: [
            EnumConstant(name: 'ok', value: 0),
            EnumConstant(name: 'nok', value: 1),
          ],
        );
        final library = Library(
          context: nativeContext,
          bindings: transformBindings([
            enumClass,
            Func(
              loadFromNativeAsset: loadFromNativeAsset,
              name: 'funcWithEnum',
              returnType: enumClass,
              parameters: [
                Parameter(
                  name: 'ptr',
                  type: PointerType(NativeType(SupportedNativeType.int16)),
                  objCConsumed: false,
                ),
              ],
              isLeaf: true,
              exposeSymbolAddress: true,
            ),
            Func(
              loadFromNativeAsset: loadFromNativeAsset,
              name: 'unwrappedFunc',
              returnType: intType,
              exposeSymbolAddress: true,
            ),
            Global(
              loadFromNativeAsset: loadFromNativeAsset,
              name: 'globalWithEnum',
              type: enumClass,
              constant: true,
              exposeSymbolAddress: true,
            ),
          ], nativeContext),
        );
        final output = library.generate();
        final outFile = File(
          path.join(nativeContext.tmpDir, 'symbol_address_wrapper_test.dart'),
        )..writeAsStringSync(output);
        try {
          expectNoAnalysisErrors(outFile.path);
        } finally {
          if (outFile.existsSync()) outFile.deleteSync();
        }
        if (loadFromNativeAsset) {
          expect(output, contains('const addresses = _SymbolAddresses();'));
          expect(output, contains('ffi.Native.addressOf(_funcWithEnum)'));
          expect(output, contains('ffi.Native.addressOf(_globalWithEnum)'));
          expect(output, contains('ffi.Native.addressOf(self.unwrappedFunc)'));
          expect(output, isNot(contains('self.funcWithEnum')));
          expect(output, isNot(contains('self.globalWithEnum')));
        } else {
          expect(
            output,
            contains('late final addresses = _SymbolAddresses(this);'),
          );
          expect(
            output,
            contains('get funcWithEnum => _library._funcWithEnumPtr;'),
          );
          expect(
            output,
            contains('get globalWithEnum => _library._globalWithEnum;'),
          );
        }
      },
    );

    test('Global.isConst', () {
      final g1 = Global(
        name: 'g1',
        type: intType,
        constantValue: const ConstantValue(type: 'int', value: '1'),
      );
      expect(g1.isConst, isTrue);

      final g2 = Global(
        name: 'g2',
        type: intType,
        constantValue: const ConstantValue(type: 'int', value: '1'),
        exposeSymbolAddress: true,
      );
      expect(g2.isConst, isFalse);

      final g3 = Global(name: 'g3', type: intType);
      expect(g3.isConst, isFalse);
    });

    test('enum_class', () async {
      final context = makeContext();
      final library = Library(
        context: context,
        header: '$licenseHeader\n',
        bindings: transformBindings([
          EnumClass(
            context: context,
            name: 'Constants',
            dartDoc: 'test line 1\ntest line 2',
            enumConstants: [
              EnumConstant(name: 'a', value: 10),
              EnumConstant(name: 'b', value: -1, dartDoc: 'negative'),
            ],
          ),
        ], context),
      );
      await _matchLib(library, 'enumclass');
    });

    test('enum_class with duplicates', () async {
      final context = makeContext();
      final library = Library(
        context: context,
        header: '$licenseHeader\n',
        bindings: transformBindings([
          EnumClass(
            context: context,
            name: 'Duplicates',
            dartDoc: 'test line 1\ntest line 2',
            enumConstants: [
              EnumConstant(
                name: 'a',
                value: 0,
                dartDoc: 'This is a unique value',
              ),
              EnumConstant(
                name: 'b',
                value: 1,
                dartDoc: 'This is an original value',
              ),
              EnumConstant(
                name: 'c',
                value: 1,
                dartDoc: 'This is a duplicate value',
              ),
            ],
          ),
        ], context),
      );
      await _matchLib(library, 'enumclass_duplicates');
    });

    test('enum_class as integers', () async {
      final context = makeContext();
      final enum1 = EnumClass(
        context: context,
        name: 'MyEnum',
        silenceWarning: true,
        enumConstants: [
          EnumConstant(name: 'value1', value: 0),
          EnumConstant(name: 'value2', value: 1),
          EnumConstant(name: 'value3', value: 2),
        ],
      );
      final enum2 = EnumClass(
        context: context,
        name: 'MyIntegerEnum',
        style: EnumStyle.intConstants,
        enumConstants: [
          EnumConstant(name: 'int1', value: 1),
          EnumConstant(name: 'int2', value: 2),
          EnumConstant(name: 'int3', value: 10),
        ],
      );
      final library = Library(
        context: context,
        header: '$licenseHeader\n',
        bindings: transformBindings([
          enum1,
          enum2,
          Func(
            name: 'acceptsEnum',
            returnType: enum1,
            parameters: [
              Parameter(name: 'value', type: enum1, objCConsumed: false),
            ],
          ),
          Func(
            name: 'acceptsInt',
            returnType: enum2,
            parameters: [
              Parameter(name: 'value', type: enum2, objCConsumed: false),
            ],
          ),
        ], context),
      );
      await _matchLib(library, 'enumclass_integers');
    });

    test('enum in structs and functions', () async {
      final context = makeContext();
      final enum1 = EnumClass(
        context: context,
        name: 'Enum1',
        silenceWarning: true,
        enumConstants: [
          EnumConstant(name: 'a', value: 0),
          EnumConstant(name: 'b', value: 1),
          EnumConstant(name: 'c', value: 2),
        ],
      );
      final enum2 = EnumClass(
        context: context,
        name: 'Enum2',
        style: EnumStyle.intConstants,
        enumConstants: [
          EnumConstant(name: 'value1', value: 0),
          EnumConstant(name: 'value2', value: 1),
          EnumConstant(name: 'value3', value: 2),
        ],
      );
      final func1 = Func(
        name: 'funcWithEnum1',
        returnType: enum1,
        parameters: [
          Parameter(type: enum1, name: 'value', objCConsumed: false),
        ],
      );
      final func2 = Func(
        name: 'funcWithEnum2',
        returnType: enum2,
        parameters: [
          Parameter(type: enum2, name: 'value', objCConsumed: false),
        ],
      );
      final func3 = Func(
        name: 'funcWithBothEnums',
        returnType: voidType,
        parameters: [
          Parameter(type: enum1, name: 'value1', objCConsumed: false),
          Parameter(type: enum2, name: 'value2', objCConsumed: false),
        ],
      );
      final struct1 = Struct(
        context: context,
        name: 'StructWithEnums',
        members: [
          CompoundMember(name: 'enum1', type: enum1),
          CompoundMember(name: 'enum2', type: enum2),
        ],
      );
      final func4 = Func(
        name: 'funcWithStruct',
        returnType: struct1,
        parameters: [
          Parameter(type: struct1, name: 'value', objCConsumed: false),
        ],
      );
      final lib = Library(
        context: context,
        header: '$licenseHeader\n',
        bindings: transformBindings([
          enum1,
          enum2,
          struct1,
          func1,
          func2,
          func3,
          func4,
        ], context),
      );
      await _matchLib(lib, 'enumclass_func_and_struct');
    });

    test('Internal conflict resolution', () async {
      final context = makeContext(
        output: Output(
          dart: DartOutput(path: Uri.file('unused')),
          style: const DynamicLibraryBindings(wrapperName: 'init_dylib'),
        ),
      );
      final library = Library(
        context: context,
        header: '$licenseHeader\n// ignore_for_file: unused_element\n',
        bindings: transformBindings([
          Func(
            name: 'test',
            returnType: NativeType(SupportedNativeType.voidType),
          ),
          Func(
            name: '_test',
            returnType: NativeType(SupportedNativeType.voidType),
          ),
          Func(
            name: '_c_test',
            returnType: NativeType(SupportedNativeType.voidType),
          ),
          Func(
            name: '_dart_test',
            returnType: NativeType(SupportedNativeType.voidType),
          ),
          Struct(
            context: context,
            name: '_Test',
            members: [
              CompoundMember(
                name: 'array',
                type: ConstantArray(
                  2,
                  NativeType(SupportedNativeType.int8),
                  // This flag is ignored for struct fields, which always use
                  // inline arrays.
                  useArrayType: true,
                ),
              ),
            ],
          ),
          Struct(context: context, name: 'ArrayHelperPrefixCollisionTest'),
          Func(
            name: 'Test',
            returnType: NativeType(SupportedNativeType.voidType),
          ),
          EnumClass(context: context, name: '_c_Test'),
          EnumClass(context: context, name: 'init_dylib'),
        ], context),
      );
      await _matchLib(library, 'internal_conflict_resolution');
    });

    test('Adds Native symbol on mismatch', () async {
      final context = makeContext(
        output: Output(
          dart: DartOutput(path: Uri.file('unused')),
          style: const NativeExternalBindings(assetId: 'test'),
        ),
      );
      final library = Library(
        context: context,
        header: '$licenseHeader\n',
        bindings: transformBindings([
          Func(
            loadFromNativeAsset: true,
            name: 'test',
            originalName: '_test',
            returnType: NativeType(SupportedNativeType.voidType),
          ),
          Global(
            loadFromNativeAsset: true,
            name: 'testField',
            originalName: '_testField',
            type: NativeType(SupportedNativeType.int16),
          ),
        ], context),
      );
      await _matchLib(library, 'native_symbol');
    });
  });

  test('boolean_dartBool', () async {
    final context = makeContext();
    final library = Library(
      context: context,
      header: licenseHeader,
      bindings: transformBindings([
        Func(
          name: 'test1',
          returnType: BooleanType(),
          parameters: [
            Parameter(name: 'a', type: BooleanType(), objCConsumed: false),
            Parameter(
              name: 'b',
              type: PointerType(BooleanType()),
              objCConsumed: false,
            ),
          ],
        ),
        Struct(
          context: context,
          name: 'Test2',
          members: [CompoundMember(name: 'a', type: BooleanType())],
        ),
      ], context),
    );
    await _matchLib(library, 'boolean_dartbool');
  });

  test('Pack Structs', () async {
    final context = makeContext();
    final library = Library(
      context: context,
      header: licenseHeader,
      bindings: transformBindings([
        Struct(
          context: context,
          name: 'NoPacking',
          pack: null,
          members: [
            CompoundMember(
              name: 'a',
              type: NativeType(SupportedNativeType.char),
            ),
          ],
        ),
        Struct(
          context: context,
          name: 'Pack1',
          pack: 1,
          members: [
            CompoundMember(
              name: 'a',
              type: NativeType(SupportedNativeType.char),
            ),
          ],
        ),
        Struct(
          context: context,
          name: 'Pack2',
          pack: 2,
          members: [
            CompoundMember(
              name: 'a',
              type: NativeType(SupportedNativeType.char),
            ),
          ],
        ),
        Struct(
          context: context,
          name: 'Pack4',
          pack: 4,
          members: [
            CompoundMember(
              name: 'a',
              type: NativeType(SupportedNativeType.char),
            ),
          ],
        ),
        Struct(
          context: context,
          name: 'Pack8',
          pack: 8,
          members: [
            CompoundMember(
              name: 'a',
              type: NativeType(SupportedNativeType.char),
            ),
          ],
        ),
        Struct(
          context: context,
          name: 'Pack16',
          pack: 16,
          members: [
            CompoundMember(
              name: 'a',
              type: NativeType(SupportedNativeType.char),
            ),
          ],
        ),
      ], context),
    );
    await _matchLib(library, 'packed_structs');
  });

  test('Union Bindings', () async {
    final context = makeContext();
    final struct1 = Struct(
      context: context,
      name: 'Struct1',
      members: [CompoundMember(name: 'a', type: charType)],
    );
    final union1 = Union(
      context: context,
      name: 'Union1',
      members: [CompoundMember(name: 'a', type: charType)],
    );
    final library = Library(
      context: context,
      header: licenseHeader,
      bindings: transformBindings([
        struct1,
        union1,
        Union(context: context, name: 'EmptyUnion'),
        Union(
          context: context,
          name: 'Primitives',
          members: [
            CompoundMember(name: 'a', type: charType),
            CompoundMember(name: 'b', type: intType),
            CompoundMember(name: 'c', type: floatType),
            CompoundMember(name: 'd', type: doubleType),
          ],
        ),
        Union(
          context: context,
          name: 'PrimitivesWithPointers',
          members: [
            CompoundMember(name: 'a', type: charType),
            CompoundMember(name: 'b', type: floatType),
            CompoundMember(name: 'c', type: PointerType(doubleType)),
            CompoundMember(name: 'd', type: PointerType(union1)),
            CompoundMember(name: 'd', type: PointerType(struct1)),
          ],
        ),
        Union(
          context: context,
          name: 'WithArray',
          members: [
            CompoundMember(
              name: 'a',
              type: ConstantArray(10, charType, useArrayType: true),
            ),
            CompoundMember(
              name: 'b',
              type: ConstantArray(10, union1, useArrayType: true),
            ),
            CompoundMember(
              name: 'b',
              type: ConstantArray(10, struct1, useArrayType: true),
            ),
            CompoundMember(
              name: 'c',
              type: ConstantArray(10, PointerType(union1), useArrayType: true),
            ),
          ],
        ),
      ], context),
    );
    await _matchLib(library, 'unions');
  });

  test('Typealias Bindings', () async {
    final context = makeContext();
    final struct2 = Struct(
      context: context,
      name: 'Struct2',
      members: [CompoundMember(name: 'a', type: doubleType)],
    );
    final struct2Typealias = Typealias(name: 'Struct2Typealias', type: struct2);
    final struct3 = Struct(context: context, name: 'Struct3');
    final struct3Typealias = Typealias(name: 'Struct3Typealias', type: struct3);
    final library = Library(
      context: context,
      header: '$licenseHeader\n',
      bindings: transformBindings([
        Typealias(
          name: 'RawUnused',
          type: Struct(context: context, name: 'Struct1'),
        ),
        Struct(
          context: context,
          name: 'WithTypealiasStruct',
          members: [CompoundMember(name: 't', type: struct2Typealias)],
        ),
        Func(
          name: 'WithTypealiasStruct',
          returnType: PointerType(
            NativeFunc(
              FunctionType(
                returnType: NativeType(SupportedNativeType.voidType),
                parameters: [],
              ),
            ),
          ),
          parameters: [
            Parameter(name: 't', type: struct3Typealias, objCConsumed: false),
          ],
        ),
        struct2,
        struct2Typealias,
        struct3,
        struct3Typealias,
      ], context),
    );
    await _matchLib(library, 'typealias');
  });
}

/// Utility to match expected bindings to the generated bindings.
Future<void> _matchLib(Library lib, String testName) async {
  final context = testContext();
  await matchLibraryWithExpected(
    context,
    lib,
    'code_generator_test_${testName}_output.dart',
    [
      'test',
      'code_generator_tests',
      'expected_bindings',
      '_expected_${testName}_bindings.dart',
    ],
  );
}
