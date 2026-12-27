// Copyright (c) 2020, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import '../config_provider/public_ast.dart' as public_ast;
import '../visitor/ast.dart';
import 'binding.dart';
import 'binding_string.dart';
import 'compound.dart';
import 'cpp_class.dart';
import 'imports.dart';
import 'local_variables.dart';
import 'pointer.dart';
import 'scope.dart';
import 'type.dart';
import 'utils.dart';
import 'writer.dart';

/// A binding to a global variable
///
/// For a C global variable -
/// ```c
/// int a;
/// ```
/// The generated dart code is -
/// <!-- no-source-file -->
/// ```dart
/// final int a = _dylib.lookup<ffi.Int32>('a').value;
/// ```
class Global extends LookUpBinding with HasLocalScope {
  final Type type;
  bool exposeSymbolAddress;
  final bool constant;
  final ConstantValue? constantValue;

  @override
  final bool loadFromNativeAsset;

  /// Whether this variable has C++ linkage, so it's accessed through the
  /// pointer returned by an `extern "C"` accessor named [cppWrapperName].
  final bool hasCppLinkage;

  bool isIncluded = false;

  bool get isConst => constantValue != null && !exposeSymbolAddress;

  /// Whether this variable holds a C++ class by value.
  bool get _isCppClass => type.typealiasType is CppClass;

  /// Whether this variable is accessed through the pointer returned by an
  /// `extern "C"` accessor named [cppWrapperName].
  ///
  /// A C++ class held by value is always accessed this way, whatever its
  /// linkage, since `@Native` fields can't hold one.
  bool get _useCppAccessor => hasCppLinkage || _isCppClass;

  Global({
    super.usr,
    super.originalName,
    required String name,
    required this.type,
    super.dartDoc,
    this.exposeSymbolAddress = false,
    this.constant = false,
    this.constantValue,
    this.loadFromNativeAsset = false,
    this.hasCppLinkage = false,
  }) : super(symbol: Symbol(name, SymbolKind.field));

  String get cppWrapperName => 'ffigen_${Namer.cSafeName(name)}';

  @override
  public_ast.AstNode? toPublicAstNode() => public_ast.Global(this);

  @override
  BindingString toBindingString(Writer w) {
    final s = StringBuffer();
    final globalVarName = name;
    s.write(makeDartDoc(dartDoc));
    if (isConst) {
      s.write(
        'const ${constantValue!.type} $globalVarName = '
        '${constantValue!.value};\n\n',
      );
      return BindingString(
        type: BindingStringType.global,
        string: s.toString(),
      );
    }
    final context = w.context;
    final dartType = type.getDartType(context);
    final ffiDartType = type.getFfiDartType(context);

    // Whether the variable is accessed through a Pointer rather than `@Native`.
    final viaPointer = !loadFromNativeAsset || _useCppAccessor;

    final baseTypealiasType = type.typealiasType;

    final String cType;
    if (type case ConstantArray(:final child) when viaPointer) {
      // Removing pointer reference for ConstantArray cType since we always wrap
      // globals with pointer below.
      cType = child.getCType(context);
    } else if (baseTypealiasType is CppClass) {
      // A C++ class held by value is opaque, so the pointer below points at the
      // object itself.
      cType = '${context.libs.prefix(ffiImport)}.Void';
    } else {
      cType = type.getCType(context);
    }

    final ptrType = '${context.libs.prefix(ffiImport)}.Pointer<$cType>';

    void generateConvertingGetterAndSetter(String pointerValue) {
      final getValue = type.convertFfiDartTypeToDartType(
        context,
        pointerValue,
        objCRetain: true,
      );
      s.write('$dartType get $globalVarName => $getValue;\n\n');
      if (!constant) {
        final releaseOldValue = type.convertFfiDartTypeToDartType(
          context,
          pointerValue,
          objCRetain: false,
        );
        final releaseStatement = type.generateRelease(context, releaseOldValue);
        final localVars = LocalVariables(localScope);
        final newValue = type.convertDartTypeToFfiDartType(
          context,
          'value',
          objCRetain: true,
          objCAutorelease: false,
          localVariables: localVars,
        );
        final releaseCode = releaseStatement != null
            ? '$releaseStatement;\n  '
            : '';
        s.write('''set $globalVarName($dartType value) {
  $releaseCode${localVars.generateDeclarations()}
  $pointerValue = $newValue;
}''');
      }
    }

    if (!viaPointer) {
      if (type case final ConstantArray arr) {
        s.writeln(makeArrayAnnotation(w, arr));
      }

      final pointerName = type.sameDartAndFfiDartType
          ? globalVarName
          : context.rootScope.addPrivate('_$globalVarName');

      s
        ..writeln(
          makeNativeAnnotation(
            w,
            nativeType: cType,
            dartName: pointerName,
            nativeSymbolName: originalName,
            isLeaf: false,
          ),
        )
        ..write('external ');
      if (constant) {
        s.write('final ');
      }

      s.writeln('$ffiDartType $pointerName;\n');

      if (!type.sameDartAndFfiDartType) {
        generateConvertingGetterAndSetter(pointerName);
      }

      if (exposeSymbolAddress) {
        w.symbolAddressWriter.addNativeSymbol(type: ptrType, name: name);
      }
    } else {
      final pointerName = context.rootScope.addPrivate('_$globalVarName');

      if (_useCppAccessor) {
        final accessorType = '$ptrType Function()';
        if (loadFromNativeAsset) {
          final accessorName = context.rootScope.addPrivate(
            '_${globalVarName}Address',
          );
          s
            ..writeln(
              makeNativeAnnotation(
                w,
                nativeType: accessorType,
                dartName: accessorName,
                nativeSymbolName: cppWrapperName,
                isLeaf: true,
              ),
            )
            ..write('external $ptrType $accessorName();\n\n')
            ..write('late final $ptrType $pointerName = $accessorName();\n\n');
        } else {
          final lookupFn = context.extraSymbols.lookupFuncName!.name;
          final nativeFunction =
              '${context.libs.prefix(ffiImport)}.NativeFunction<$accessorType>';
          s.write(
            'late final $ptrType $pointerName = '
            "$lookupFn<$nativeFunction>('$cppWrapperName')"
            '.asFunction<$accessorType>()();\n\n',
          );
        }
      } else {
        final lookupFn = context.extraSymbols.lookupFuncName!.name;
        s.write(
          'late final $ptrType $pointerName = '
          "$lookupFn<$cType>('$originalName');\n\n",
        );
      }
      if (baseTypealiasType is Compound) {
        if (baseTypealiasType.isOpaque) {
          s.write('$ptrType get $globalVarName => $pointerName;\n\n');
        } else {
          s.write('$ffiDartType get $globalVarName => $pointerName.ref;\n\n');
        }
      } else if (baseTypealiasType is ConstantArray) {
        s.write('$ffiDartType get $globalVarName => $pointerName;\n\n');
      } else if (baseTypealiasType is CppClass) {
        // The variable owns the object, so the wrapper must not. Assigning to
        // it needs C++ copy assignment, so there's no setter.
        s.write(
          '$dartType get $globalVarName => '
          '${baseTypealiasType.name}.fromPointer($pointerName);\n\n',
        );
      } else if (type.sameDartAndFfiDartType) {
        s.write('$dartType get $globalVarName => $pointerName.value;\n\n');
        if (!constant) {
          s.write(
            'set $globalVarName($dartType value) =>'
            '$pointerName.value = value;\n\n',
          );
        }
      } else {
        generateConvertingGetterAndSetter('$pointerName.value');
      }

      if (exposeSymbolAddress) {
        // Add to SymbolAddress in writer.
        if (loadFromNativeAsset) {
          w.symbolAddressWriter.addTopLevelPointer(
            type: ptrType,
            name: name,
            ptrName: pointerName,
          );
        } else {
          w.symbolAddressWriter.addSymbol(
            type: ptrType,
            name: name,
            ptrName: pointerName,
          );
        }
      }
    }

    return BindingString(type: BindingStringType.global, string: s.toString());
  }

  @override
  String? toCppBindingString(Writer w) {
    if (!_useCppAccessor || isConst) return null;
    // decltype keeps const and array types exact without respelling them.
    return '''
FFIGEN_EXPORT decltype(&$originalName) $cppWrapperName() {
  return &$originalName;
}

''';
  }

  @override
  void visitChildren(Visitor visitor) {
    super.visitChildren(visitor);
    if (isConst) return;
    visitor.visit(type);
    visitor.visit(ffiImport);
    // The self import is for `Native.addressOf`, which C++ accessors don't use.
    if (loadFromNativeAsset && exposeSymbolAddress && !_useCppAccessor) {
      visitor.visit(selfImport);
    }
  }

  @override
  void visit(Visitation visitation) => visitation.visitGlobal(this);
}

/// A constant value for a [Global].
class ConstantValue {
  final String type;
  final String value;

  const ConstantValue({required this.type, required this.value});
}
