// Copyright (c) 2022, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import '../code_generator.dart';
import '../config_provider/public_ast.dart' as public_ast;
import '../context.dart';
import '../header_parser/sub_parsers/api_availability.dart';
import '../visitor/ast.dart';
import 'binding_string.dart';
import 'local_variables.dart';
import 'scope.dart';
import 'utils.dart';
import 'writer.dart';

class ObjCInterface extends BindingType with ObjCMethods, HasLocalScope {
  @override
  final Context context;
  ObjCInterface? superType;
  bool filled = false;

  String? module;
  ObjCClassGlobal? classObject;
  late final ObjCInternalGlobal _isKindOfClass;
  late final ObjCMsgSendFunc _isKindOfClassMsgSend;
  final protocols = <ObjCProtocol>[];
  final categories = <ObjCCategory>[];
  final subtypes = <ObjCInterface>[];
  final ApiAvailability apiAvailability;

  // Filled by ListBindingsVisitation.
  bool generateAsStub = false;

  bool isIncluded = false;
  bool includeCategories = true;

  ObjCInterface({
    super.usr,
    required String super.originalName,
    String? name,
    this.module,
    super.dartDoc,
    required this.apiAvailability,
    required this.context,
    super.isInternal = false,
  }) : super(
         name:
             context.objCBuiltInFunctions.getBuiltInInterfaceName(
               originalName,
             ) ??
             name ??
             originalName,
       ) {
    _isKindOfClass = context.objCBuiltInFunctions.getSelObject(
      'isKindOfClass:',
    );
    _isKindOfClassMsgSend = context.objCBuiltInFunctions.getMsgSendFunc(
      BooleanType(),
      [
        Parameter(
          name: 'clazz',
          type: PointerType(objCObjectType),
          objCConsumed: false,
        ),
      ],
    );
  }

  static ObjCInterface forBlockArgs(
    Context context,
    String name,
    String originalName,
    List<Parameter> params,
  ) {
    final itf = ObjCInterface(
      originalName: originalName,
      name: name,
      apiAvailability: ApiAvailability.all,
      context: context,
      isInternal: true,
    );
    for (final p in params) {
      itf.addMethod(
        ObjCMethod(
          context: context,
          originalName: p.originalName,
          name: p.originalName,
          kind: ObjCMethodKind.propertyGetter,
          isClassMethod: false,
          isOptional: false,
          returnType: p.type,
          params: const [],
          family: null,
          apiAvailability: ApiAvailability.all,
          ownershipAttribute: ObjCMethodOwnership.notRetained,
          consumesSelfAttribute: false,
        ),
      );
    }
    return itf;
  }

  void addProtocol(ObjCProtocol? proto) {
    if (proto != null) protocols.add(proto);
  }

  void fillClassObject() {
    classObject ??= ObjCClassGlobal(
      '_class_${symbol.oldName}',
      originalName,
      module,
    );
  }

  @override
  bool get isObjCImport =>
      context.objCBuiltInFunctions.getBuiltInInterfaceName(originalName) !=
      null;

  bool get unavailable => apiAvailability.availability == Availability.none;

  @override
  ApiAvailability computeAvailability(Context context, [Set<Type>? visited]) =>
      apiAvailability;

  @override
  public_ast.AstNode? toPublicAstNode() => public_ast.ObjCInterface(this);

  @override
  BindingString toBindingString(Writer w) {
    final context = w.context;
    final s = StringBuffer();
    s.write('\n');
    if (generateAsStub) {
      s.write('''
/// WARNING: $name is a stub. To generate bindings for this class, include
/// $originalName in your config's objc-interfaces list.
///
''');
    }
    s.write(makeDartDoc(dartDoc));
    final deprecatedAnnotation = apiAvailability.deprecatedAnnotation;
    if (deprecatedAnnotation != null) {
      s.write('$deprecatedAnnotation\n');
    }

    final ctorBody = [
      apiAvailability.runtimeCheck(
        ObjCBuiltInFunctions.checkOsVersion.gen(context),
        originalName,
      ),
      if (!generateAsStub) 'assert(isA(object\$));',
    ].nonNulls.join('\n    ');

    final rawObjType = PointerType(objCObjectType).getCType(context);
    final wrapObjType = ObjCBuiltInFunctions.objectBase.gen(context);
    final protos = [
      wrapObjType,
      ...[superType, ...protocols].nonNulls.map((p) => p.getDartType(context)),
    ];

    s.write('''
extension type $name._($wrapObjType object\$) implements ${protos.join(',')} {
  /// Constructs a [$name] that points to the same underlying object as [other].
  $name.as($wrapObjType other) : object\$ = other {
    $ctorBody
  }

  /// Constructs a [$name] that wraps the given raw object pointer.
  $name.fromPointer($rawObjType other,
      {bool retain = false, bool release = false}) :
          object\$ = $wrapObjType(other, retain: retain, release: release) {
    $ctorBody
  }

${generateAsStub ? '' : _generateStaticMethods(w)}
}

''');

    if (!generateAsStub) {
      s.write('''
extension $name\$Methods on $name {
${generateInstanceMethodBindings(w, this)}
}

''');
    }

    return BindingString(
      type: BindingStringType.objcInterface,
      string: s.toString(),
    );
  }

  String _generateStaticMethods(Writer w) {
    final context = w.context;
    final wrapObjType = ObjCBuiltInFunctions.objectBase.gen(context);
    final s = StringBuffer();
    final isKindOfClass = _isKindOfClassMsgSend.invoke(
      context,
      'obj.ref.pointer',
      _isKindOfClass.name,
      [classObject!.name],
    );

    s.write('''
  /// Returns whether [obj] is an instance of [$name].
  static bool isA($wrapObjType? obj) => obj == null 
      ? false 
      : $isKindOfClass;
''');

    s.write(generateStaticMethodBindings(w, this));

    final newMethod = methods
        .where(
          (ObjCMethod m) =>
              m.isClassMethod &&
              m.family == ObjCMethodFamily.new_ &&
              m.params.isEmpty &&
              m.originalName == 'new',
        )
        .firstOrNull;
    if (newMethod != null && originalName != 'NSString') {
      s.write('''
  /// Returns a new instance of $name constructed with the default `new` method.
  $name() : this.as(${newMethod.name}().object\$);
''');
    }

    return s.toString();
  }

  @override
  String getCType(Context context) =>
      PointerType(objCObjectType).getCType(context);

  @override
  String getDartType(Context context) =>
      isObjCImport ? '${context.libs.prefix(objcPkgImport)}.$name' : name;

  @override
  String getNativeType(Context context, {String varName = ''}) => 'id $varName';

  @override
  String getObjCBlockSignatureType(Context context) => getDartType(context);

  @override
  bool get sameFfiDartAndCType => true;

  @override
  bool get sameDartAndCType => false;

  @override
  bool get sameDartAndFfiDartType => false;

  @override
  String convertDartTypeToFfiDartType(
    Context context,
    String value, {
    required bool objCRetain,
    required bool objCAutorelease,
    required LocalVariables localVariables,
  }) => ObjCInterface.generateGetId(
    context,
    value,
    objCRetain,
    objCAutorelease,
    localVariables,
  );

  static String generateGetId(
    Context context,
    String value,
    bool objCRetain,
    bool objCAutorelease,
    LocalVariables localVariables, {
    bool isNullable = false,
  }) {
    final dot = isNullable ? '?.' : '.';
    final fallback = isNullable
        ? ' ?? ${context.libs.prefix(ffiImport)}.nullptr'
        : '';
    final refExpr = '$value${dot}ref';
    // We store object.ref in a local variable to work around a limitation of
    // Finalizable. See https://dartbug.com/63348 for context.
    final refName = localVariables.addVariable('ref', refExpr);
    final method = objCRetain
        ? (objCAutorelease
              ? 'retainAndAutorelease()'
              : 'retainAndReturnPointer()')
        : (objCAutorelease ? 'autorelease()' : 'pointer');
    return '$refName$dot$method$fallback';
  }

  @override
  String convertFfiDartTypeToDartType(
    Context context,
    String value, {
    required bool objCRetain,
    String? objCEnclosingClass,
  }) => ObjCInterface.generateConstructor(
    getDartType(context),
    value,
    objCRetain,
  );

  static String generateConstructor(
    String className,
    String value,
    bool objCRetain,
  ) {
    final ownershipFlags = 'retain: $objCRetain, release: true';
    return '$className.fromPointer($value, $ownershipFlags)';
  }

  @override
  String? generateRetain(String value) =>
      '(__bridge id)(__bridge_retained void*)($value)';

  @override
  String? generateRelease(Context context, String value) =>
      '$value.ref.release()';

  @override
  void visit(Visitation visitation) => visitation.visitObjCInterface(this);

  // Set typeGraphOnly to true to skip iterating methods and other children, and
  // just iterate the DAG of interfaces, categories, and protocols. This is
  // useful for visitors that need to ensure super types are visited first.
  @override
  void visitChildren(Visitor visitor, {bool typeGraphOnly = false}) {
    if (!typeGraphOnly) {
      super.visitChildren(visitor);
      visitor.visit(classObject);
      visitor.visit(_isKindOfClass);
      visitor.visit(_isKindOfClassMsgSend);
      visitMethods(visitor);
      visitor.visit(objcPkgImport);

      // In the type DAG, categories link to their parent interface, not the
      // other way around. So don't iterate these categories as part of the DAG.
      visitor.visitAll(categories);
    }

    visitor.visit(superType);
    visitor.visitAll(protocols);

    // Note: Don't visit subtypes here, because they shouldn't affect transitive
    // inclusion. Including an interface shouldn't auto-include all its
    // subtypes, even as stubs.
  }

  @override
  bool isSupertypeOf(Type other) {
    other = other.typealiasType;
    if (other is ObjCInterface) {
      for (ObjCInterface? t = other; t != null; t = t.superType) {
        if (t == this) return true;
      }
    }
    return false;
  }
}
