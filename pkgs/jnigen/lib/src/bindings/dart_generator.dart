// Copyright (c) 2023, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:convert';
import 'dart:io';

import 'package:meta/meta.dart';

import '../config/config_types.dart';
import '../elements/elements.dart';
import '../logging/logging.dart';
import '../tools/gradle_tools.dart';
import '../util/dart_executable.dart';
import '../util/string_util.dart';
import 'resolver.dart';
import 'visitor.dart';

/// Version of jnigen. Keep in sync with `pubspec.yaml` removing the `-wip`
/// suffix.
@visibleForTesting
const String version = '1.1.2';

/// Version of package:jni. Keep in sync with package:jni's `pubspec.yaml`.
@visibleForTesting
const String jniMajorVersion = '1';
@visibleForTesting
const String jniMinorVersion = '2';

// Import prefixes.
const _jni = r'jni$_';
const _core = r'core$_';

// dart:core types
const _override = '@$_core.override';

// package:jni types.
const _jType = '$_jni.JType';
const _jPointer = '$_jni.JObjectPtr';
const _jGlobalReference = '$_jni.JGlobalReference';
const _jArray = '$_jni.JArray';
const _jObject = '$_jni.JObject';
const _jObjectTypePrefix = '$_jni.\$JObject\$';
const _jResult = '$_jni.JniResult';
const _jThrowable = '$_jni.JThrowablePtr';
const _methodInvocation = '$_jni.MethodInvocation';
const _protectedExtension = '$_jni.ProtectedJniExtensions';
const _voidPointer = '$_jni.Pointer<$_jni.Void>';
const _internal = '@$_jni.internal';

// Prefixes and suffixes.
const _typeParamPrefix = '\$';

/// Used for Dart-only bindings.
const _self = 'this';

// Local variable names for references.
const _classRefVar = r'_$$classRef';
const _selfRefVar = r'_$$selfRef';

// Docs.
const _releaseInstruction =
    '  /// The returned object must be released after use, '
    'by calling the [release] method.';

extension on Iterable<String> {
  /// Similar to [join] but adds the [separator] to the end as well.
  String delimited([String separator = '']) {
    return map((e) => '$e$separator').join();
  }
}

extension on String {
  String encloseIfNotEmpty(String open, String close) {
    if (isEmpty) return this;
    return '$open$this$close';
  }
}

extension on DeclaredType {
  List<T> mapTypeParameters<T>(
    T Function(bool isNullable, ReferredType definedType) mapper,
  ) {
    final result = <T>[];
    final offset = classDecl.allTypeParams.length - params.length;
    for (var i = 0; i < classDecl.allTypeParams.length; ++i) {
      final param = i >= offset ? params[i - offset] : DeclaredType.object;
      result.add(mapper(classDecl.allTypeParams[i].isNullable, param));
    }
    return result;
  }
}

extension on Method {
  bool get isSuspendFun => asyncReturnType != null;
  bool get isAsyncVoid => asyncReturnType?.name == 'kotlin.Unit';

  String returnTypeMaybeAsync(TypeVisitor<String> generator) => isAsyncVoid
      ? '$_core.Future<void>'
      : isSuspendFun
          ? '$_core.Future<${asyncReturnType!.accept(generator)}>'
          : returnType.accept(generator);

  List<Param> get paramsMaybeAsync {
    final p = params.toList();
    if (isSuspendFun) {
      p.removeLast();
    }
    return p;
  }
}

String? _mavenJavadocUrl(JniGenerator config) {
  final mavenDownloads = config.input.mavenDownloads;
  if (mavenDownloads == null) {
    return null;
  }

  final dependencies = GradleTools.deps([
    ...mavenDownloads.sourceDeps,
    ...mavenDownloads.jarOnlyDeps,
  ]);

  // We cannot reliably determine which Maven artifact owns a class when
  // multiple dependencies are configured.
  if (dependencies.length != 1) {
    return null;
  }

  return dependencies.single.staticJavadocUrl;
}

String _newLine({int depth = 0}) {
  return '\n${'  ' * depth}';
}

@visibleForTesting
String escapeDartString(String value) {
  const escapes = <int, String>{
    0x08: r'\b',
    0x09: r'\t',
    0x0A: r'\n',
    0x0B: r'\v',
    0x0C: r'\f',
    0x0D: r'\r',
    0x24: r'\$',
    0x27: r"\'",
    0x5C: r'\\',
  };

  final result = StringBuffer();

  for (final codeUnit in value.codeUnits) {
    final escaped = escapes[codeUnit];
    if (escaped != null) {
      result.write(escaped);
    } else {
      result.writeCharCode(codeUnit);
    }
  }

  return result.toString();
}

/// **Naming Convention**
///
/// Let's take the following code as an example:
///
/// <!-- no-source-file -->
/// ```dart
/// Method definition
/// void f<T extends num, U>(JType<T> $T, JType<U> $U, T t, U u) {
///   // ...
/// }
/// f<int, String>($T, $U, t, u); // Calling the Method
/// ```
///
/// Here `f` will be replaced according to the place of usage.
///
/// * `fArgsDef` refers to `T t, U u` – the arguments in the method
///   definition.
/// * `fArgsCall` refer to `t, u` – the arguments passed to call the method.
/// * `fTypeParamsDef` refers to `<T extends num, U>` – the type parameters
///   of the method at the point of definition.
/// * `fTypeParamsCall` refers to `<int, String>` – the type parameters when
///   calling, or whenever we don't want to have the `extends` keyword.
/// * `fTypeClassesDef` refers to `JType<T> $T, JType<U> $U`.
/// * `fTypeClassesCall` refers to `$T, $U` when calling the method.
class DartGenerator extends Visitor<Classes, Future<void>> {
  final JniGenerator config;

  late final String? mavenJavadocUrl = _mavenJavadocUrl(config);

  DartGenerator(this.config);
  // Do not change this.
  static const autoGeneratedNotice = '// AUTO GENERATED BY JNIGEN $version. '
      'DO NOT EDIT!\n';
  static const defaultImports = '''
import 'dart:core' as $_core;
import 'dart:core' show Object, String;

import 'package:jni/_internal.dart' as $_jni;
import 'package:jni/jni.dart' as $_jni;

''';

  // Sort alphabetically.
  static const defaultLintSuppressions = '''
// ignore_for_file: annotate_overrides
// ignore_for_file: argument_type_not_assignable
// ignore_for_file: camel_case_extensions
// ignore_for_file: camel_case_types
// ignore_for_file: constant_identifier_names
// ignore_for_file: comment_references
// ignore_for_file: doc_directive_unknown
// ignore_for_file: file_names
// ignore_for_file: inference_failure_on_untyped_parameter
// ignore_for_file: invalid_internal_annotation
// ignore_for_file: invalid_use_of_internal_member
// ignore_for_file: library_prefixes
// ignore_for_file: lines_longer_than_80_chars
// ignore_for_file: no_leading_underscores_for_library_prefixes
// ignore_for_file: no_leading_underscores_for_local_identifiers
// ignore_for_file: non_constant_identifier_names
// ignore_for_file: only_throw_errors
// ignore_for_file: overridden_fields
// ignore_for_file: prefer_double_quotes
// ignore_for_file: unintended_html_in_doc_comment
// ignore_for_file: unnecessary_cast
// ignore_for_file: unnecessary_non_null_assertion
// ignore_for_file: unnecessary_parenthesis
// ignore_for_file: unused_element
// ignore_for_file: unused_field
// ignore_for_file: unused_import
// ignore_for_file: unused_local_variable
// ignore_for_file: unused_shown_name
// ignore_for_file: use_super_parameters

''';

  static const versionCheck = '''
const _\$jniVersionCheck =
    $_jni.JniVersionCheck($jniMajorVersion, $jniMinorVersion);
''';

  static Uri _partFileUri(Uri libraryUri) {
    final segments = libraryUri.pathSegments.toList();
    final fileName = segments.last;

    segments[segments.length - 1] =
        '${fileName.substring(0, fileName.length - '.dart'.length)}'
        '.internal.dart';

    return libraryUri.replace(pathSegments: segments);
  }

  static String _fileUriLiteral(Uri uri) {
    final name =
        Uri.encodeComponent(uri.pathSegments.last).replaceAll("'", '%27');
    return "'$name'";
  }

  Future<void> _checkPartFile(Uri libraryUri) async {
    final partUri = _partFileUri(libraryUri);
    final partFile = File.fromUri(partUri);

    final entityType = await FileSystemEntity.type(
      partFile.path,
      followLinks: false,
    );

    if (entityType == FileSystemEntityType.notFound) {
      return;
    }

    if (entityType != FileSystemEntityType.file) {
      throw StateError(
        'Cannot overwrite ${partFile.path}: not a regular file.',
      );
    }

    final content = await partFile.readAsString();

    if (!content.startsWith('// AUTO GENERATED BY JNIGEN ')) {
      throw StateError(
        'Cannot overwrite non-generated file: ${partFile.path}',
      );
    }

    final expectedDirective = 'part of ${_fileUriLiteral(libraryUri)};';

    if (!content.contains(expectedDirective)) {
      throw StateError(
        'Part file ${partFile.path} belongs to another library.',
      );
    }
  }

  Future<void> _writePartFile(
    Uri libraryUri,
    StringBuffer privateSink,
  ) async {
    await _checkPartFile(libraryUri);

    final partFile = File.fromUri(_partFileUri(libraryUri));

    await partFile.create(recursive: true);

    await partFile.writeAsString(
      '$autoGeneratedNotice\n'
      '$defaultLintSuppressions\n'
      'part of ${_fileUriLiteral(libraryUri)};\n\n'
      '$privateSink',
    );
  }

  /// Run dart format command on [path].
  Future<void> _runDartFormat(String path) async {
    log.info('Running dart format...');
    final formatRes = await Process.run(dartExecutable, ['format', path]);
    // if negative exit code, likely due to an interrupt.
    if (formatRes.exitCode > 0) {
      log.fatal(
        'Dart format completed with exit code ${formatRes.exitCode} '
        'This usually means there\'s a syntax error in bindings.\n'
        'Please look at the generated files and report a bug: \n'
        'https://github.com/dart-lang/native/issues/new?labels=package%3Ajnigen\n',
      );
    }
  }

  @override
  Future<void> visit(Classes node) async {
    final root = config.output.dart.path;
    final preamble = config.output.preamble;
    if (config.output.dart.structure == OutputStructure.singleFile) {
      final filePrivateSink = StringBuffer();
      final file = File.fromUri(root);

      await _checkPartFile(root);

      await file.create(recursive: true);
      log.info('Generating bindings');

      final s = file.openWrite();

      s.writeln(autoGeneratedNotice);
      s.writeln(preamble);
      s.writeln(defaultLintSuppressions);
      s.writeln(defaultImports);

      final partUri = _partFileUri(root);
      s.writeln('part ${_fileUriLiteral(partUri)};');

      filePrivateSink.writeln(versionCheck);

      final resolver = Resolver(
        importedClasses: config.importedClasses,
        currentClass: null, // Single file mode.
        inputClassNames: node.decls.keys.toSet(),
      );

      final classGenerator = _ClassGenerator(
        config,
        s,
        filePrivateSink,
        resolver,
        mavenJavadocUrl,
      );

      for (final classDecl in node.decls.values) {
        classDecl.accept(classGenerator);
      }

      await s.close();

      await _writePartFile(root, filePrivateSink);

      await _runDartFormat(file.path);
      await _runDartFormat(File.fromUri(partUri).path);

      return;
    }

    final files = <String, List<ClassDecl>>{};
    final packages = <String, Set<String>>{};
    for (final classDecl in node.decls.values) {
      final fileClass = Resolver.getFileClassName(classDecl.binaryName);

      files.putIfAbsent(fileClass, () => <ClassDecl>[]);
      files[fileClass]!.add(classDecl);

      packages.putIfAbsent(classDecl.packageName, () => {});
      packages[classDecl.packageName]!.add(fileClass.split('.').last);
    }

    log.info('Using dart root = $root');
    {
      final rootDirectory = Directory.fromUri(root);
      if (rootDirectory.existsSync()) {
        final files = rootDirectory.listSync(recursive: true).whereType<File>();
        final filesToRemove = <File>[];
        for (final file in files) {
          final stream = file.openRead();
          final firstLine = await stream
              .transform(const Utf8Decoder())
              .transform(const LineSplitter())
              .first;
          if (firstLine.startsWith('// AUTO GENERATED BY JNIGEN ')) {
            log.fine('Removing old file ${file.path}');
            filesToRemove.add(file);
          } else {
            throw StateError('''
A file that was not generated by JNIgen was found in ${root.path}: ${file.path}.''');
          }
        }
        await filesToRemove.map((file) => file.delete()).wait;
      }
    }
    for (var fileClassName in files.keys) {
      final relativeFileName = '${fileClassName.replaceAll('.', '/')}.dart';

      final dartFileUri = root.resolve(relativeFileName);

      final dartFile = await File.fromUri(dartFileUri).create(recursive: true);

      log.fine('$fileClassName -> ${dartFile.path}');

      final classesInFile = files[fileClassName]!;

      final dartFileStream = dartFile.openWrite();

      dartFileStream.writeln(autoGeneratedNotice);
      dartFileStream.writeln(preamble);
      dartFileStream.writeln(defaultLintSuppressions);
      dartFileStream.writeln(defaultImports);

      final s = StringBuffer();
      final filePrivateSink = StringBuffer();

      final resolver = Resolver(
        importedClasses: config.importedClasses,
        currentClass: fileClassName,
        inputClassNames: node.decls.keys.toSet(),
      );

      final classGenerator = _ClassGenerator(
        config,
        s,
        filePrivateSink,
        resolver,
        mavenJavadocUrl,
      );

      for (final classDecl in classesInFile) {
        classDecl.accept(classGenerator);
      }

      dartFileStream.writeAll(resolver.importStrings, '\n');
      dartFileStream.writeln();

      if (filePrivateSink.isNotEmpty) {
        final partUri = _partFileUri(dartFileUri);

        dartFileStream.writeln(
          'part ${_fileUriLiteral(partUri)};',
        );

        await _writePartFile(dartFileUri, filePrivateSink);
      }

      dartFileStream.writeln(s.toString());

      await dartFileStream.close();
    }
    // write _package.dart export files
    for (var package in packages.keys) {
      final dirUri = root.resolve('${package.replaceAll('.', '/')}/');
      final exportFileUri = dirUri.resolve('_package.dart');
      final exportFile = File.fromUri(exportFileUri);
      exportFile.createSync(recursive: true);
      final exports = (packages[package]!.toList()..sort())
          .map((cls) => "export '$cls.dart';")
          .join('\n');
      exportFile.writeAsStringSync(autoGeneratedNotice + exports);
    }
    await _runDartFormat(root.toFilePath());
    log.info('Completed.');
  }
}

/// Generates the Dart class definition, type class, and the array extension.
class _ClassGenerator extends Visitor<ClassDecl, void> {
  final JniGenerator config;
  final StringSink s;
  final StringSink filePrivateSink;
  final Resolver resolver;
  final String? mavenJavadocUrl;

  _ClassGenerator(
    this.config,
    this.s,
    this.filePrivateSink,
    this.resolver,
    this.mavenJavadocUrl,
  );

  void generateFieldsAndMethods(
    ClassDecl node,
    String classRef, {
    required StringSink staticSink,
    required StringSink instanceSink,
    required StringSink staticPrivateSink,
    required StringSink instancePrivateSink,
  }) {
    final instanceClassRef = '${node.finalName}.$classRef';
    final staticFieldGenerator = _FieldGenerator(
      config,
      resolver,
      staticSink,
      accessorSink: staticPrivateSink,
      isTopLevel: node.isTopLevel,
      classRef: classRef,
    );
    final instanceFieldGenerator = _FieldGenerator(
      config,
      resolver,
      instanceSink,
      accessorSink: instancePrivateSink,
      isTopLevel: node.isTopLevel,
      classRef: instanceClassRef,
    );
    for (final field in node.fields) {
      field.accept(
          field.isStatic ? staticFieldGenerator : instanceFieldGenerator);
    }
    final staticMethodGenerator = _MethodGenerator(
      config,
      resolver,
      staticSink,
      accessorSink: staticPrivateSink,
      mavenJavadocUrl: mavenJavadocUrl,
      isTopLevel: node.isTopLevel,
      classRef: classRef,
    );
    final instanceMethodGenerator = _MethodGenerator(
      config,
      resolver,
      instanceSink,
      accessorSink: instancePrivateSink,
      mavenJavadocUrl: mavenJavadocUrl,
      isTopLevel: node.isTopLevel,
      classRef: instanceClassRef,
    );
    for (final method in node.methods) {
      method.accept(method.isStatic || method.isConstructor
          ? staticMethodGenerator
          : instanceMethodGenerator);
    }
  }

  String writeClassRef(ClassDecl node, StringSink classRefSink) {
    final internalName = node.internalName;
    final modifier = node.isTopLevel ? '' : '  static ';
    final classRef = node.isTopLevel ? '_${node.finalName}Class' : '_class';
    classRefSink.write('''
${modifier}final $classRef = $_jni.JClass.forName(r'$internalName');

    ''');
    return classRef;
  }

  @override
  void visit(ClassDecl node) {
    if (node.isStub) {
      _writeStub(node);
    } else {
      _writeClass(node);
    }

    if (!node.isTopLevel) {
      _writeTypeClass(node);
    }

    log.finest('Generated bindings for class ${node.binaryName}');
  }

  void _writeClass(ClassDecl node) {
    if (node.isTopLevel) {
      // If the class is top-level, only generate its methods and fields.
      final classRef = writeClassRef(node, filePrivateSink);
      final sink = StringBuffer();
      generateFieldsAndMethods(
        node,
        classRef,
        staticSink: s,
        instanceSink: sink,
        staticPrivateSink: filePrivateSink,
        instancePrivateSink: filePrivateSink,
      );
      s.write(sink);
      return;
    }
    // Docs.
    s.write('/// from: `${node.binaryName}`\n');
    node.javadoc?.accept(_DocGenerator(s, depth: 0));

    // Class definition.
    final name = node.finalName;
    final superName = node.superclass!.accept(
      _TypeGenerator(resolver, includeNullability: false),
    );
    final interfaces = node.interfaces.map(
      (interface) => interface.accept(
        _TypeGenerator(resolver, includeNullability: false),
      ),
    );
    final implementsClause = {superName, ...interfaces}.join(', ');
    final typeParamsDef = node.allTypeParams
        .accept(const _TypeParamDef())
        .join(', ')
        .encloseIfNotEmpty('<', '>');
    final typeParams = node.allTypeParams.map((typeParam) => typeParam.name);
    final typeParamsCall = typeParams
        .map((typeParam) => '$_typeParamPrefix$typeParam')
        .join(', ')
        .encloseIfNotEmpty('<', '>');
    s.write('''
extension type $name$typeParamsDef._($_jObject _\$this) implements $implementsClause {
''');

    final staticPrivateSink = StringBuffer();
    final classRef = writeClassRef(node, staticPrivateSink);

    // Static TypeClass getter.
    s.writeln(
      '  /// The type which includes information such as the signature of this class.',
    );
    final typeClassName = node.typeClassName;
    s.write('''
  static const $_jType<$name> type = $typeClassName();
''');

    final instanceSink = StringBuffer();
    final instancePrivateSink = StringBuffer();

    // Fields and Methods
    generateFieldsAndMethods(
      node,
      classRef,
      staticSink: s,
      instanceSink: instanceSink,
      staticPrivateSink: staticPrivateSink,
      instancePrivateSink: instancePrivateSink,
    );

    // Operators
    for (final MapEntry(key: operator, value: method)
        in node.operators.entries) {
      method.accept(
          _OperatorGenerator(resolver, instanceSink, operator: operator));
    }
    node.compareTo?.accept(_ComparatorGenerator(resolver, instanceSink));

    if (node.declKind == DeclKind.interfaceKind) {
      final interfaceMixinName = node.finalInterfaceMixinName;

      staticPrivateSink.write('''
  /// Maps a specific port to the implemented interface.
  static final $_core.Map<$_core.int, $interfaceMixinName> _\$impls = {};
''');

      staticPrivateSink.write('''
  static $_jni.JObjectPtr _\$invoke(
    $_core.int port,
    $_jni.JObjectPtr descriptor,
    $_jni.JObjectPtr args,
  ) {
    return _\$invokeMethod(
      port,
      $_methodInvocation.fromAddresses(
        0,
        descriptor.address,
        args.address,
      ),
    );
  }

  static final $_jni.Pointer<
          $_jni.NativeFunction<
              $_jni.JObjectPtr Function(
                  $_jni.Int64, $_jni.JObjectPtr, $_jni.JObjectPtr)>>
      _\$invokePointer = $_jni.Pointer.fromFunction(_\$invoke);

  static $_jni.Pointer<$_jni.Void> _\$invokeMethod(
    $_core.int \$p,
    $_methodInvocation \$i,
  ) {
    try {
      final \$d = \$i.methodDescriptor.toDartString(releaseOriginal: true);
      final \$a = \$i.args;
    ''');

      final proxyMethodIf = _InterfaceMethodIf(
        resolver,
        staticPrivateSink,
      );

      for (final method in node.methods) {
        method.accept(proxyMethodIf);
      }

      staticPrivateSink.write('''
    } catch (e) {
      return $_protectedExtension.newDartException(e);
    }
    return $_jni.nullptr;
  }

''');

      s.write('''
  static void implementIn$typeParamsDef(
    $_jni.JImplementer implementer,
    $interfaceMixinName$typeParamsCall \$impl,
  ) {
    late final $_jni.RawReceivePort \$p;
    \$p = $_jni.RawReceivePort((\$m) {
      if (\$m == null) {
        _\$impls.remove(\$p.sendPort.nativePort);
        \$p.close();
        return;
      }
      final \$i = $_methodInvocation.fromMessage(\$m);
      final \$r = _\$invokeMethod(\$p.sendPort.nativePort, \$i);
      \$i.args?.release();
      $_protectedExtension.returnResult(\$i.result, \$r);

    });
    implementer.add(
      r'${node.binaryName}',
      \$p,
      _\$invokePointer,
      [
''');

      final interfaceAsyncMethod = _InterfaceIfAsyncMethod(
        resolver,
        s,
        implClassName: interfaceMixinName,
      );

      for (final method in node.methods) {
        method.accept(interfaceAsyncMethod);
      }

      s.write('''
      ],
    );
    final \$a = \$p.sendPort.nativePort;
    _\$impls[\$a] = \$impl;
  }

  factory $name.implement(
    $interfaceMixinName$typeParamsCall \$impl,
  ) {
    final \$i = $_jni.JImplementer();
    implementIn(\$i, \$impl);
    return \$i.implement<$name$typeParamsCall>();
  }
''');
    }

    // Writing any custom code provided for this class.
    final customBody = config.customClassBody[node.binaryName];
    if (customBody != null) {
      s.writeln(customBody);
    }

    s.write(staticPrivateSink);

    s.write('''
}
''');

    final instanceMethods = instanceSink.toString();
    if (instanceMethods.isNotEmpty) {
      s.write('''
  extension $name\$\$Methods$typeParamsDef on $name$typeParamsCall {
    $instanceMethods
    $instancePrivateSink
  }
  ''');
    }

    // Abstract and concrete Impl class definition.
    // Used for interface implementation.
    if (node.declKind == DeclKind.interfaceKind) {
      final interfaceMixinName = node.finalInterfaceMixinName;
      // Abstract Impl class.
      final abstractFactoryArgs = node.methods
          .accept(_AbstractImplFactoryArg(resolver))
          .join(_newLine(depth: 2))
          .encloseIfNotEmpty('{', '}');
      s.write('''
abstract base mixin class $interfaceMixinName$typeParamsDef {
  factory $interfaceMixinName(
    $abstractFactoryArgs
  ) = _$interfaceMixinName$typeParamsCall;

''');
      final abstractImplMethod = _AbstractImplMethod(resolver, s);
      for (final method in node.methods) {
        method.accept(abstractImplMethod);
      }
      s.writeln('}');

      // Concrete Impl class.
      // This is for passing closures instead of implementing the class.
      final concreteCtorArgs = node.methods
          .accept(_ConcreteImplClosureCtorArg(resolver))
          .join(_newLine(depth: 2))
          .encloseIfNotEmpty('{', '}');
      final setClosures = node.methods
          .map((method) => '_${method.finalName} = ${method.finalName}')
          .join(', ')
          .encloseIfNotEmpty(' :  ', '');
      filePrivateSink.write('''

final class _$interfaceMixinName$typeParamsDef with $interfaceMixinName$typeParamsCall {
  _$interfaceMixinName(
    $concreteCtorArgs
  )$setClosures;

''');
      final concreteClosureDef =
          _ConcreteImplClosureDef(resolver, filePrivateSink);
      for (final method in node.methods) {
        method.accept(concreteClosureDef);
      }
      filePrivateSink.writeln();
      final concreteMethodDef = _ConcreteImplMethod(resolver, filePrivateSink);
      for (final method in node.methods) {
        method.accept(concreteMethodDef);
      }
      filePrivateSink.writeln('}');
    }
  }

  void _writeStub(ClassDecl node) {
    final name = node.finalName;
    final javaName = node.binaryName;
    s.write('''
/// from: `$javaName`
///
/// WARNING: $name is a stub. To generate bindings for this class, include
/// $javaName in your config's classes list.
///
''');
    node.javadoc?.accept(_DocGenerator(s, depth: 0));

    final superName = node.superclass!.accept(
      _TypeGenerator(resolver, includeNullability: false),
    );
    final interfaces = node.interfaces.map(
      (interface) => interface.accept(
        _TypeGenerator(resolver, includeNullability: false),
      ),
    );
    final implementsClause = {superName, ...interfaces}.join(', ');

    s.write('''
extension type $name._($_jObject _\$this) implements $implementsClause {
  static const $_jType<$name> type = ${node.typeClassName}();
}

''');
  }

  void _writeTypeClass(ClassDecl node) {
    final name = node.finalName;
    final typeClassName = node.typeClassName;
    final signature = node.signature;

    s.write('''
final class $typeClassName extends $_jType<$name> {
  $_internal
  const $typeClassName();

  $_internal
  $_override
  String get signature => r'$signature';
}

''');
  }
}

/// Generates the JavaDoc comments.
class _DocGenerator extends Visitor<JavaDocComment, void> {
  final StringSink s;
  final int depth;

  const _DocGenerator(this.s, {required this.depth});

  @override
  void visit(JavaDocComment node) {
    final link = RegExp('{@link ([^{}]+)}');
    final indent = '  ' * depth;
    final comments = node.comment
        .replaceAllMapped(link, (match) => match.group(1) ?? '')
        .replaceAll('#', '\\#')
        .replaceAll('<p>', '')
        .replaceAll('</p>', '\n')
        .replaceAll('<b>', '__')
        .replaceAll('</b>', '__')
        .replaceAll('<em>', '_')
        .replaceAll('</em>', '_')
        .split('\n')
        .join('\n$indent///');
    s.write('''
$indent///
$indent/// $comments
''');
  }
}

/// Generates the user-facing Dart type.
class _TypeGenerator extends TypeVisitor<String> {
  final Resolver? resolver;

  /// Whether the top-type of the current type being visited is nullable.
  ///
  /// For example the top-type of `T` in `Foo<T extends Bar>` is `Bar`, this
  /// will be true if `Bar` is nullable.
  final bool isTopTypeNullable;

  final bool forInterfaceImplementation;
  final bool forInterfaceInvoker;

  /// Whether or not to return the equivalent boxed type class for primitives.
  /// Only for interface implemetation.
  final bool boxPrimitives;

  /// Whether the generic types should be erased.
  final bool typeErasure;

  final bool includeNullability;

  /// Whether the type is used inside `JArray`.
  final bool arrayType;

  const _TypeGenerator(
    this.resolver, {
    this.forInterfaceImplementation = false,
    this.forInterfaceInvoker = false,
    this.boxPrimitives = false,
    this.typeErasure = false,
    this.includeNullability = true,
    this.arrayType = false,
    this.isTopTypeNullable = true,
  });

  @override
  String visitArrayType(ArrayType node) {
    final innerType = node.elementType;
    final nullable =
        includeNullability && node.isNullable && isTopTypeNullable ? '?' : '';
    final typeGenerator = _TypeGenerator(
      resolver,
      forInterfaceImplementation: forInterfaceImplementation,
      typeErasure: forInterfaceImplementation,
      includeNullability: true,
      arrayType: true,
      isTopTypeNullable: true,
    );
    if (innerType is PrimitiveType) {
      return '$_jni.J${innerType.accept(typeGenerator)}Array$nullable';
    }
    return '$_jArray<${innerType.accept(typeGenerator)}>$nullable';
  }

  @override
  String visitDeclaredType(DeclaredType node) {
    if (node.classDecl.isObject || !node.classDecl.isIncluded) {
      // The class is not generated, fall back to `JObject`.
      return super.visitDeclaredType(node);
    }
    final nullable =
        includeNullability && node.isNullable && isTopTypeNullable ? '?' : '';

    final allTypeParams = node.mapTypeParameters(
      (isNullable, definedType) {
        return definedType.accept(_TypeGenerator(
          resolver,
          forInterfaceImplementation: forInterfaceImplementation,
          typeErasure: forInterfaceImplementation,
          includeNullability: true,
          arrayType: false,
          isTopTypeNullable: isNullable,
        ));
      },
    );

    final typeParams =
        typeErasure ? '' : allTypeParams.join(', ').encloseIfNotEmpty('<', '>');
    final prefix = resolver?.resolvePrefix(node.classDecl) ?? '';
    return '$prefix${node.classDecl.finalName}$typeParams$nullable';
  }

  @override
  String visitPrimitiveType(PrimitiveType node) {
    if (arrayType) {
      return node.name.capitalize();
    }
    if (node.name == 'void') {
      return 'void';
    }
    if (boxPrimitives) {
      return '$_jni.J${node.boxedName}';
    }
    return '$_core.${node.dartType}';
  }

  @override
  String visitTypeVar(TypeVar node) {
    // TODO(https://github.com/dart-lang/native/issues/704): Tighten to
    // typevar bounds instead.
    {
      final nullable =
          includeNullability && node.isNullable && isTopTypeNullable ? '?' : '';
      if (typeErasure || forInterfaceInvoker) {
        return '$_jObject$nullable';
      }
      if (forInterfaceImplementation && node.origin.parent is Method) {
        return '$_jObject$nullable';
      }
    }
    final nullable = includeNullability && node.isNullable ? '?' : '';
    return '$_typeParamPrefix${node.name}$nullable';
  }

  @override
  String visitWildcard(Wildcard node) {
    // TODO(https://github.com/dart-lang/native/issues/701): Support wildcards.
    if (node.superBound != null || node.extendsBound == null) {
      // Dart does not support `* super T` wildcards. Fall back to Object?.
      return super.visitWildcard(node);
    }
    final typeGenerator = _TypeGenerator(
      resolver,
      arrayType: arrayType,
      forInterfaceImplementation: forInterfaceImplementation,
      includeNullability:
          includeNullability && node.isNullable && isTopTypeNullable,
      typeErasure: typeErasure,
      isTopTypeNullable: true,
    );
    return node.extendsBound!.accept(typeGenerator);
  }

  @override
  String visitNonPrimitiveType(ReferredType node) {
    final nullable =
        includeNullability && isTopTypeNullable && node.isNullable ? '?' : '';
    return '$_jObject$nullable';
  }
}

/// Generates the type class.
class _TypeClassGenerator extends TypeVisitor<String> {
  /// Whether the top-type of the current type being visited is nullable.
  ///
  /// For example the top-type of `T` in `Foo<T extends Bar>` is `Bar`, this
  /// will be true if `Bar` is nullable.
  final bool isTopTypeNullable;

  /// Whether or not to return the equivalent boxed type class for primitives.
  /// Only for interface implemetation.
  final bool boxPrimitives;

  /// Whether or not to find the correct type variable from the static map.
  /// Only for interface implemetation.
  final bool forInterfaceImplementation;

  /// Whether the generic types should be erased.
  final bool typeErasure;

  final bool includeNullability;

  final Resolver resolver;

  _TypeClassGenerator(
    this.resolver, {
    this.boxPrimitives = false,
    this.forInterfaceImplementation = false,
    this.includeNullability = true,
    this.typeErasure = false,
    this.isTopTypeNullable = true,
  });

  @override
  String visitArrayType(ArrayType node) {
    final innerTypeClass = node.elementType.accept(
      _TypeClassGenerator(
        resolver,
        boxPrimitives: false,
        forInterfaceImplementation: forInterfaceImplementation,
        // Do type erasure for interface implementation.
        typeErasure: forInterfaceImplementation,
        isTopTypeNullable: true,
      ),
    );
    final innerType = node.elementType.accept(
      _TypeGenerator(
        resolver,
        forInterfaceImplementation: forInterfaceImplementation,
        // Do type erasure for interface implementation.
        typeErasure: forInterfaceImplementation,
        arrayType: true,
        isTopTypeNullable: true,
      ),
    );
    if (node.elementType is PrimitiveType) {
      return '$_jni.J${innerType}Array.type';
    }
    return '$_jArray.type<$innerType>($innerTypeClass)';
  }

  @override
  String visitDeclaredType(DeclaredType node) {
    if (node.classDecl.isObject || !node.classDecl.isIncluded) {
      // The class is not generated, fall back to `JObject`.
      return super.visitDeclaredType(node);
    }
    final type = node.classDecl.finalName;
    final prefix = resolver.resolvePrefix(node.classDecl);
    return '$prefix$type.type';
  }

  @override
  String visitPrimitiveType(PrimitiveType node) {
    return boxPrimitives
        ? '$_jni.J${node.boxedName}.type'
        : '$_jni.j${node.name}.type';
  }

  @override
  String visitWildcard(Wildcard node) {
    // TODO(https://github.com/dart-lang/native/issues/701): Support wildcards.
    if (node.superBound != null || node.extendsBound == null) {
      // Dart does not support `* super T` wildcards. Fall back to Object?.
      return super.visitWildcard(node);
    }
    final typeClassGenerator = _TypeClassGenerator(
      resolver,
      boxPrimitives: boxPrimitives,
      forInterfaceImplementation: forInterfaceImplementation,
      includeNullability:
          includeNullability && node.isNullable && isTopTypeNullable,
      typeErasure: typeErasure,
      isTopTypeNullable: true,
    );
    return node.extendsBound!.accept(typeClassGenerator);
  }

  @override
  String visitNonPrimitiveType(ReferredType node) {
    return 'const $_jObjectTypePrefix$Type\$()';
  }
}

class _TypeParamDef extends Visitor<TypeParam, String> {
  const _TypeParamDef();

  @override
  String visit(TypeParam node) {
    // TODO(https://github.com/dart-lang/native/issues/704): resolve the actual
    // type being extended, if any.
    final nullable = node.isNullable ? '?' : '';
    return '$_typeParamPrefix${node.name} extends $_jObject$nullable';
  }
}

class _JniResultGetter extends TypeVisitor<String> {
  final Resolver resolver;

  _JniResultGetter(this.resolver);

  @override
  String visitPrimitiveType(PrimitiveType node) {
    if (node.name == 'void') return 'check()';
    if (node.name == 'double') return 'doubleFloat';
    if (node.name == 'int') return 'integer';
    return node.name;
  }

  @override
  String visitNonPrimitiveType(ReferredType node) {
    final type = node.accept(_TypeGenerator(resolver));
    return 'object<$type>()';
  }
}

/// Type signature for Dart and C's varargs.
///
/// When `isFfi` is `true`, it generates the ffi type signature for vararg.
///
/// For example `ffi.Int32` is an ffi type signature while `int` is a Dart one.
class _TypeSig extends TypeVisitor<String> {
  final bool isFfi;

  const _TypeSig({required this.isFfi});

  @override
  String visitPrimitiveType(PrimitiveType node) {
    if (isFfi) return '$_jni.${node.ffiVarArgType}';
    if (node.name == 'boolean') return '$_core.int';
    return '$_core.${node.dartType}';
  }

  @override
  String visitNonPrimitiveType(ReferredType node) {
    return _voidPointer;
  }
}

class _ToNativeSuffix extends TypeVisitor<String> {
  const _ToNativeSuffix();

  @override
  String visitPrimitiveType(PrimitiveType node) {
    if (node.name == 'boolean') {
      return ' ? 1 : 0';
    }
    return '';
  }

  @override
  String visitNonPrimitiveType(ReferredType node) {
    return '.pointer';
  }
}

class _FieldGenerator extends Visitor<Field, void> {
  final JniGenerator config;
  final Resolver resolver;
  final StringSink s;
  final StringSink accessorSink;
  final bool isTopLevel;
  final String classRef;

  const _FieldGenerator(
    this.config,
    this.resolver,
    this.s, {
    required this.accessorSink,
    required this.isTopLevel,
    required this.classRef,
  });

  String get modifier => isTopLevel ? '' : '  static ';

  void writeAccessor(Field node) {
    final name = node.finalName;
    final staticOrInstance = node.isStatic ? 'static' : 'instance';
    final descriptor = node.type.descriptor;
    accessorSink.write('''
${modifier}final _id_$name =
      $classRef.${staticOrInstance}FieldId(
        r'${node.name}',
        r'$descriptor',
      );
''');
  }

  String getter(Field node) {
    final name = node.finalName;
    final self = node.isStatic ? classRef : _self;
    final String typeClass;
    if (node.type is PrimitiveType || node.type is ArrayType) {
      typeClass = node.type.accept(_TypeClassGenerator(resolver));
    } else {
      final type = node.type.accept(_TypeGenerator(resolver,
          typeErasure: true, includeNullability: false));
      typeClass = '$type.type';
    }
    final getter = node.type.isNullable ? 'getNullable' : 'get';
    return '_id_$name.$getter($self, $typeClass)';
  }

  String setter(Field node) {
    final name = node.finalName;
    final self = node.isStatic ? classRef : _self;
    final String typeClass;
    if (node.type is PrimitiveType || node.type is ArrayType) {
      typeClass = node.type.accept(_TypeClassGenerator(resolver));
    } else {
      final type = node.type.accept(_TypeGenerator(resolver,
          typeErasure: true, includeNullability: false));
      typeClass = '$type.type';
    }
    return '_id_$name.set($self, $typeClass, value)';
  }

  void writeDocs(Field node, {required bool writeReleaseInstructions}) {
    final originalDecl = '${node.type} ${node.name}';
    s.writeln('  /// from: `${node.modifiers.join(' ')} $originalDecl`');
    if (node.type is! PrimitiveType && writeReleaseInstructions) {
      s.writeln(_releaseInstruction);
    }
    node.javadoc?.accept(_DocGenerator(s, depth: 1));
  }

  @override
  void visit(Field node) {
    // Check if it should be a `static const` getter.
    if (node.isFinal && node.isStatic && node.defaultValue != null) {
      final name = node.finalName;
      final value = node.defaultValue!;
      if (value is num || value is bool) {
        writeDocs(node, writeReleaseInstructions: false);
        s.writeln('${modifier}const $name = $value;');
        return;
      }
    }

    // Accessors.
    writeAccessor(node);

    // Getter docs.
    writeDocs(node, writeReleaseInstructions: true);

    final name = node.finalName;
    final ifStatic = node.isStatic && !isTopLevel ? 'static ' : '';
    final type = node.type.accept(_TypeGenerator(resolver));
    s.write('  $ifStatic$type get $name => ');
    s.write(getter(node));
    s.writeln(' as $type;\n');
    if (!node.isFinal) {
      // Setter docs.
      writeDocs(node, writeReleaseInstructions: true);

      s.write('  ${ifStatic}set $name($type value) => ');
      s.write(setter(node));
      s.writeln(';\n');
    }
  }
}

class _MethodTypeSig extends Visitor<Method, String> {
  final bool isFfi;

  const _MethodTypeSig({required this.isFfi});

  @override
  String visit(Method node) {
    final callParams = node.params
        .map((param) => param.type)
        .accept(_TypeSig(isFfi: isFfi))
        .join(', ');
    final args = [
      _voidPointer,
      '$_jni.JMethodIDPtr',
      isFfi && callParams.isNotEmpty
          ? '$_jni.VarArgs<($callParams${node.params.length == 1 ? ',' : ''})>'
          : callParams,
    ].join(', ');
    final isCtor = node.isConstructor;
    final isVoid = node.returnType.name == 'void';
    final returnType = !isCtor && isVoid ? _jThrowable : _jResult;
    return '$returnType Function($args)';
  }
}

/// Generates Dart bindings for Java methods.
class _MethodGenerator extends Visitor<Method, void> {
  final JniGenerator config;
  final Resolver resolver;
  final StringSink s;
  final StringSink accessorSink;
  final String? mavenJavadocUrl;
  final bool isTopLevel;
  final String classRef;

  const _MethodGenerator(
    this.config,
    this.resolver,
    this.s, {
    required this.accessorSink,
    required this.mavenJavadocUrl,
    required this.isTopLevel,
    required this.classRef,
  });

  String? _javadocUrl(Method node) {
    final baseUrl = mavenJavadocUrl;
    if (baseUrl == null) {
      return null;
    }

    final classDecl = node.classDecl;
    final packageName = classDecl.packageName;
    final packagePath = packageName.replaceAll('.', '/');

    final binaryClassName = packageName.isEmpty
        ? classDecl.binaryName
        : classDecl.binaryName.substring(packageName.length + 1);

    final className = binaryClassName.replaceAll(r'$', '.');

    final parameterTypes = node.params
        .map((param) => param.type.name.replaceAll(r'$', '.'))
        .join(',');

    final methodName =
        node.isConstructor ? className.split('.').last : node.name;

    final classUrl = packagePath.isEmpty
        ? '$baseUrl/$className.html'
        : '$baseUrl/$packagePath/$className.html';

    return '$classUrl#$methodName($parameterTypes)';
  }

  String get modifier => isTopLevel ? '' : '  static ';

  String _idName(Method node) {
    final name = node.finalName;
    switch (node.methodKind) {
      case MethodKind.normal:
        return name;
      case MethodKind.getter:
        return 'get\$$name';
      case MethodKind.setter:
        return 'set\$$name';
    }
  }

  void writeAccessor(Method node) {
    final idName = _idName(node);
    final kind = node.isConstructor
        ? 'constructor'
        : node.isStatic
            ? 'staticMethod'
            : 'instanceMethod';
    final descriptor = node.descriptor;

    accessorSink.write('''
${modifier}final _id_$idName = $classRef.${kind}Id(
''');

    if (!node.isConstructor) {
      accessorSink.writeln("    r'${node.name}',");
    }

    accessorSink.write('''
    r'$descriptor',
  );
''');

    final ffiSig = node.accept(const _MethodTypeSig(isFfi: true));
    final dartSig = node.accept(const _MethodTypeSig(isFfi: false));
    final methodName = node.accept(const _CallMethodName());

    accessorSink.write('''

${modifier}final _$idName = $_protectedExtension
    .lookup<$_jni.NativeFunction<$ffiSig>>('$methodName')
    .asFunction<$dartSig>();
''');
  }

  String constructor(Method node) {
    final idName = _idName(node);
    final params = [
      '$_classRefVar.pointer',
      '_id_$idName.pointer',
      ...node.params.accept(const _ParamCall()),
    ].join(', ');
    final typeParamsCall = node.classDecl.allTypeParams
        .map((typeParam) => '$_typeParamPrefix${typeParam.name}')
        .join(', ')
        .encloseIfNotEmpty('<', '>');
    return '_$idName($params).object'
        '<${node.classDecl.finalName}$typeParamsCall>()';
  }

  String methodCall(Method node) {
    final idName = _idName(node);
    final params = [
      node.isStatic ? '$_classRefVar.pointer' : '$_selfRefVar.nonNullPointer',
      '_id_$idName.pointer',
      ...node.params.accept(const _ParamCall()),
    ].join(', ');
    final resultGetter = node.returnType.accept(_JniResultGetter(resolver));
    return '_$idName($params).$resultGetter';
  }

  @override
  void visit(Method node) {
    // Accessors
    writeAccessor(node);

    // Docs
    s.write('  /// from: `');
    if (node.kotlinFunction != null) {
      _writeKotlinSignature(node);
      s.writeln('`');
    } else {
      s.writeAll(node.modifiers.map((m) => '$m '));
      s.write('${node.returnType} ${node.name}(');
      s.writeAll(node.params.map((p) => '${p.type} ${p.name}'), ', ');
      s.writeln(')`');
    }
    if (node.returnType is! PrimitiveType || node.isConstructor) {
      s.writeln(_releaseInstruction);
    }
    if (node.javadoc != null) {
      node.javadoc!.accept(_DocGenerator(s, depth: 1));
    } else {
      final url = _javadocUrl(node);
      if (url != null) {
        s.writeln('  ///');
        s.writeln('  /// See the [Java documentation]($url).');
      }
    }

    // This is needed to keep the references alive in the scope while waiting
    // for the FFI call.
    final paramsForReferences = node.isSuspendFun
        ? node.params.sublist(0, node.params.length - 1)
        : node.params;
    final localReferences = paramsForReferences
        .accept(const _ParamReference())
        .where((ref) => ref.isNotEmpty)
        .toList();
    // We store object.reference in a local variable to work around a limitation
    // of Finalizable. See https://dartbug.com/63348 for context.
    if (node.isStatic || node.isConstructor) {
      localReferences.insert(0, 'final $_classRefVar = $classRef.reference;');
    } else {
      localReferences.insert(0, 'final $_selfRefVar = reference;');
    }
    if (node.isConstructor && node.typeParams.isEmpty) {
      final className = node.classDecl.finalName;
      final name = node.finalName;
      final ctorName = name == 'new\$' ? className : '$className.$name';
      final paramsDef = node.params.accept(_ParamDef(resolver)).delimited(', ');
      final ctorExpr = constructor(node);
      s.write('''
  factory $ctorName($paramsDef) {
    ${localReferences.join(_newLine(depth: 2))}
    return $ctorExpr;
  }

''');
      return;
    }

    final name = node.finalName;
    final String returnType;
    if (node.isConstructor) {
      final typeParamsCall = node.classDecl.allTypeParams
          .map((typeParam) => '$_typeParamPrefix${typeParam.name}')
          .join(', ')
          .encloseIfNotEmpty('<', '>');
      returnType = '${node.classDecl.finalName}$typeParamsCall';
    } else {
      returnType = node.returnTypeMaybeAsync(_TypeGenerator(resolver));
    }
    final ifStatic =
        (node.isStatic || node.isConstructor) && !isTopLevel ? 'static ' : '';
    final defArgs = node.params.accept(_ParamDef(resolver)).toList();
    final typeParamsDef = [
      if (node.isConstructor) ...node.classDecl.allTypeParams,
      ...node.typeParams,
    ].accept(const _TypeParamDef()).join(', ').encloseIfNotEmpty('<', '>');
    if (node.isSuspendFun) {
      defArgs.removeLast();
    }
    final params = defArgs.delimited(', ');
    if (node.isDeprecated) {
      final message =
          node.javadoc?.deprecatedMessage ?? 'This Java method is deprecated.';

      s.writeln(
        "  @core\$_.Deprecated('${escapeDartString(message)}')",
      );
    }
    if (node.methodKind == MethodKind.getter) {
      s.write('  $ifStatic$returnType get $name ');
    } else if (node.methodKind == MethodKind.setter) {
      final type = node.params[0].type.accept(_TypeGenerator(resolver));
      final paramName = node.params[0].finalName;
      s.write('  $ifStatic set $name($type $paramName) ');
    } else {
      s.write('  $ifStatic$returnType $name$typeParamsDef($params)');
    }
    final callExpr = node.isConstructor ? constructor(node) : methodCall(node);
    if (node.isSuspendFun) {
      final asyncReturnType = node.asyncReturnType!;
      final isNullable = asyncReturnType.isNullable;
      final continuation = node.params.last.finalName;
      s.write('''async {
    final \$p = $_jni.ReceivePort();
    final _\$$continuation = $_protectedExtension.newPortContinuation(\$p);
    ${localReferences.join(_newLine(depth: 2))}
    final \$r = $callExpr;
    _\$$continuation.release();
    $_jObject${isNullable ? '?' : ''} \$o;
    if (${isNullable ? '\$r != null && ' : ''}\$r.isInstanceOf($_jni.coroutineSingletonsClass)) {
      \$r.release();
      final \$a = await \$p.first;
      \$o = ${isNullable ? '\$a == 0 ? null :' : ''}$_jObject.fromReference(
          $_jGlobalReference($_jPointer.fromAddress(\$a)));
      if (${isNullable ? '\$o != null && ' : ''}\$o.isInstanceOf($_jni.result\$Class)) {
        \$o = $_jni.resultValueField.get(\$o, const ${_jObjectTypePrefix}Type\$());
      } else if (${isNullable ? '\$o != null && ' : ''}\$o.isInstanceOf($_jni.result\$FailureClass)) {
        final \$e =
            $_jni.failureExceptionField.get(\$o, const ${_jObjectTypePrefix}Type\$());
        \$o.release();
        $_jni.Jni.throwException(\$e.reference.toPointer());
      }
    } else {
      \$o = \$r;
    }
''');

      if (node.isAsyncVoid) {
        s.write('    return;');
      } else {
        final returningType = asyncReturnType
            .accept(_TypeGenerator(resolver, includeNullability: false));
        final returningTypeNullable =
            asyncReturnType.accept(_TypeGenerator(resolver));
        final returningTypeErased = asyncReturnType.accept(_TypeGenerator(
            resolver,
            includeNullability: false,
            typeErasure: true));
        final returningTypeClass =
            asyncReturnType.accept(_TypeClassGenerator(resolver));
        final extraAs = returningType != returningTypeErased
            ? ' as $returningTypeNullable'
            : '';
        s.write('''
    return \$o${isNullable ? '?' : ''}.as<$returningTypeErased>(
      $returningTypeClass,
      releaseOriginal: true,
    )$extraAs;''');
      }

      s.write('''
  }

''');
    } else {
      final returning = returnType == 'void' ? callExpr : 'return $callExpr';
      s.writeln('''{
    ${localReferences.join(_newLine(depth: 2))}
    $returning;
  }
''');
    }
  }

  void _writeKotlinSignature(Method node) {
    final kotlinFunction = node.kotlinFunction!;
    final typeParams = [
      ...node.classDecl.allTypeParams,
      ...node.typeParams,
    ];

    if (kotlinFunction.isPublic) {
      s.write('public ');
    }
    if (kotlinFunction.isPrivate) {
      s.write('private ');
    }
    if (kotlinFunction.isProtected) {
      s.write('protected ');
    }
    if (kotlinFunction.isInternal) {
      s.write('internal ');
    }
    if (kotlinFunction.isSuspend) {
      s.write('suspend ');
    }
    if (kotlinFunction.isOperator) {
      s.write('operator ');
    }
    s.write('fun ');
    final whereClauses = <String>[];
    if (kotlinFunction.typeParameters.isNotEmpty) {
      s.write('<');
      for (final t in kotlinFunction.typeParameters) {
        final typeParameters = t.upperBounds
            .map((bound) => '${t.name} : ${bound.toDocComment(typeParams)}');
        if (typeParameters.length == 1) {
          s.write(typeParameters.single);
        } else {
          s.write(t.name);
          whereClauses.addAll(typeParameters);
        }
      }
      s.write('> ');
    }
    s.write('${kotlinFunction.kotlinName}(');
    s.writeAll(kotlinFunction.valueParameters.map((p) {
      final KotlinType type;
      final String prefix;
      if (p.varargElementType != null) {
        prefix = 'vararg ';
        type = p.varargElementType!;
      } else {
        prefix = '';
        type = p.type;
      }
      return '$prefix${p.name}: ${type.toDocComment(typeParams)}';
    }), ', ');
    s.write('): ${kotlinFunction.returnType.toDocComment(typeParams)}');
    if (whereClauses.isNotEmpty) {
      s.write(' where ');
      s.writeAll(whereClauses, ', ');
    }
  }
}

/// Method parameter's definition.
///
/// For example `Foo foo` in:
/// <!-- no-source-file -->
/// ```dart
/// void bar(Foo foo) => ...
/// ```
class _ParamDef extends Visitor<Param, String> {
  final Resolver resolver;
  final bool methodGenericErasure;

  const _ParamDef(this.resolver, {this.methodGenericErasure = false});

  @override
  String visit(Param node) {
    final type = node.type.accept(
      _TypeGenerator(
        resolver,
        forInterfaceImplementation: methodGenericErasure,
      ),
    );
    return '$type ${node.finalName}';
  }
}

/// Method parameter reference as a local variable.
///
/// `JReference`s are finalizable, in order to make sure they will be kept alive
/// in the method's scope they have to be assigned to a local variable.
///
/// For example:
/// <!-- no-source-file -->
/// ```dart
/// final _foo = foo.reference;
/// ```
class _ParamReference extends Visitor<Param, String> {
  const _ParamReference();

  @override
  String visit(Param node) {
    if (node.type is PrimitiveType) {
      return '';
    }
    final nullable = node.isNullable ? '?' : '';
    final orDefault = node.isNullable ? ' ?? $_jni.jNullReference' : '';
    return 'final _\$${node.finalName} = '
        '${node.finalName}$nullable.reference$orDefault;';
  }
}

/// Method parameter used in calling the native method.
///
/// For example `foo.reference.pointer` in:
/// <!-- no-source-file -->
/// ```dart
/// void bar(Foo foo) => _bar(foo.reference.pointer);
/// ```
class _ParamCall extends Visitor<Param, String> {
  const _ParamCall();

  @override
  String visit(Param node) {
    final nativeSuffix = node.type.accept(const _ToNativeSuffix());
    final nonPrimitive = node.type is PrimitiveType ? '' : r'_$';
    final paramCall = '$nonPrimitive${node.finalName}$nativeSuffix';
    return paramCall;
  }
}

/// A pair of [StringBuffer]s that can create an expression from the outer layer
/// inwards.
///
/// For example:
/// <!-- no-source-file -->
/// ```dart
/// final buffer = OutsideInBuffer(); // asterisk (*) is used to show the middle
/// buffer.appendLeft('f('); // f(*
/// buffer.prependRight('x)'); // f(*x)
/// buffer.appendLeft('g('); // f(g(*x)
/// buffer.prependRight('y) + '); // f(g(*y) + x)
/// buffer.toString(); // f(g(y) + x)
/// ```
@visibleForTesting
class OutsideInBuffer {
  final StringBuffer _leftBuffer;
  final StringBuffer _rightBuffer;

  OutsideInBuffer()
      : _leftBuffer = StringBuffer(),
        _rightBuffer = StringBuffer();

  void prependRight(Object? object) {
    final s = object.toString();
    for (var i = 0; i < s.length; ++i) {
      _rightBuffer.write(s[s.length - i - 1]);
    }
  }

  void appendLeft(Object? object) {
    _leftBuffer.write(object);
  }

  @override
  String toString() {
    return _leftBuffer.toString() + _rightBuffer.toString().reversed;
  }
}

/// Method defintion for Impl abstract class used for interface implementation.
class _AbstractImplMethod extends Visitor<Method, void> {
  final Resolver resolver;
  final StringSink s;

  _AbstractImplMethod(this.resolver, this.s);

  @override
  void visit(Method node) {
    final returnType = node.returnTypeMaybeAsync(
      _TypeGenerator(resolver, forInterfaceImplementation: true),
    );
    final name = node.finalName;
    final args = node.paramsMaybeAsync
        .accept(_ParamDef(resolver, methodGenericErasure: true))
        .join(', ');
    s.writeln('  $returnType $name($args);');
    if (returnType == 'void') {
      s.writeln('  $_core.bool get $name\$async => false;');
    }
  }
}

/// Closure defintion for concrete Impl class used for interface implementation.
class _ConcreteImplClosureDef extends Visitor<Method, void> {
  final Resolver resolver;
  final StringSink s;

  _ConcreteImplClosureDef(this.resolver, this.s);

  @override
  void visit(Method node) {
    final returnType = node.returnTypeMaybeAsync(
        _TypeGenerator(resolver, forInterfaceImplementation: true));
    final name = node.finalName;
    final args = node.paramsMaybeAsync
        .accept(_ParamDef(resolver, methodGenericErasure: true))
        .join(', ');
    s.writeln('  final $returnType Function($args) _$name;');
    if (returnType == 'void') {
      s.writeln('  final $_core.bool $name\$async;');
    }
  }
}

/// Closure argument for the factory of the implementation's abstract class.
/// Used for interface implementation.
class _AbstractImplFactoryArg extends Visitor<Method, String> {
  final Resolver resolver;

  _AbstractImplFactoryArg(this.resolver);

  @override
  String visit(Method node) {
    final returnType = node.returnTypeMaybeAsync(
      _TypeGenerator(resolver, forInterfaceImplementation: true),
    );
    final name = node.finalName;
    final args = node.paramsMaybeAsync
        .accept(_ParamDef(resolver, methodGenericErasure: true))
        .join(', ');
    final functionArg = 'required $returnType Function($args) $name,';
    if (node.returnType.name == 'void') {
      return '$functionArg $_core.bool $name\$async,';
    }
    return functionArg;
  }
}

/// Closure argument for concrete Impl class constructor.
/// Used for interface implementation.
class _ConcreteImplClosureCtorArg extends Visitor<Method, String> {
  final Resolver resolver;

  _ConcreteImplClosureCtorArg(this.resolver);

  @override
  String visit(Method node) {
    final returnType = node.returnTypeMaybeAsync(
      _TypeGenerator(resolver, forInterfaceImplementation: true),
    );
    final name = node.finalName;
    final args = node.paramsMaybeAsync
        .accept(_ParamDef(resolver, methodGenericErasure: true))
        .join(', ');
    final functionArg = 'required $returnType Function($args) $name,';
    if (node.returnType.name == 'void') {
      return '$functionArg this.$name\$async = false,';
    }
    return functionArg;
  }
}

/// Method defintion for concrete Impl class used for interface implementation.
class _ConcreteImplMethod extends Visitor<Method, void> {
  final Resolver resolver;
  final StringSink s;

  _ConcreteImplMethod(this.resolver, this.s);

  @override
  void visit(Method node) {
    final returnType = node.returnTypeMaybeAsync(
      _TypeGenerator(resolver, forInterfaceImplementation: true),
    );
    final name = node.finalName;
    final argsDef = node.paramsMaybeAsync
        .accept(_ParamDef(resolver, methodGenericErasure: true))
        .join(', ');
    final argsCall =
        node.paramsMaybeAsync.map((param) => param.finalName).join(', ');
    s.write('''
  $returnType $name($argsDef) {
    return _$name($argsCall);
  }''');
  }
}

/// The if statement to check which method has been called from the proxy class.
class _InterfaceMethodIf extends Visitor<Method, void> {
  final Resolver resolver;
  final StringSink s;

  _InterfaceMethodIf(this.resolver, this.s);

  static String _invoke(Resolver resolver, Method node) {
    final name = node.finalName;
    final params = node.paramsMaybeAsync;
    final out = StringBuffer();
    out.write('_\$impls[\$p]!.$name(');
    for (var i = 0; i < params.length; ++i) {
      params[i].accept(_InterfaceParamCast(resolver, out, paramIndex: i));
      out.writeln(',');
    }
    out.write(')');
    return out.toString();
  }

  @override
  void visit(Method node) {
    final signature = node.javaSig;
    s.write('''
        if (\$d == r'$signature') {
''');
    final result = _invoke(resolver, node);
    const returnBox = _InterfaceReturnBox();
    final returnValue = node.returnType.accept(returnBox);

    if (node.isSuspendFun) {
      final resume =
          node.isAsyncVoid ? 'resumeWithVoidFuture' : 'resumeWithFuture';
      final contArg = StringBuffer();
      node.params.last.accept(_InterfaceParamCast(resolver, contArg,
          paramIndex: node.params.length - 1));
      s.write('''
          final _\$\$contRef = $contArg.reference;
          final \$r = $_jni.KotlinContinuation.fromReference(_\$\$contRef)
              .$resume($result);
          return $returnValue;
''');
    } else {
      final isVoid = node.returnType.name == 'void';
      final saveResult = isVoid ? '' : 'final \$r = ';
      s.write('''
          $saveResult$result
''');
      s.write(''';
          return $returnValue;
''');
    }
    s.write('''
        }
''');
  }
}

/// The if statement within the async methods list to conditionally add methods.
class _InterfaceIfAsyncMethod extends Visitor<Method, void> {
  final Resolver resolver;
  final StringSink s;
  final String implClassName;

  _InterfaceIfAsyncMethod(this.resolver, this.s, {required this.implClassName});

  @override
  void visit(Method node) {
    if (node.returnType.name != 'void') {
      return;
    }
    final signature = node.javaSig;
    final name = node.finalName;
    s.write('''
        if (\$impl.$name\$async) r'$signature',
''');
  }
}

/// Generates casting to the correct parameter type from the list of JObject
/// arguments received from the call to the proxy class.
class _InterfaceParamCast extends Visitor<Param, void> {
  final Resolver resolver;
  final StringSink s;
  final int paramIndex;

  _InterfaceParamCast(this.resolver, this.s, {required this.paramIndex});

  @override
  void visit(Param node) {
    final type = node.type.accept(_TypeGenerator(
      resolver,
      forInterfaceImplementation: true,
      forInterfaceInvoker: true,
      boxPrimitives: true,
    ));
    s.write('(\$a![$paramIndex] as $type)');
    if (node.type is PrimitiveType) {
      // Convert to Dart type.
      final dartType = (node.type as PrimitiveType).dartType.capitalize();
      s.write('.toDart$dartType(releaseOriginal: true)');
    }
  }
}

/// Boxes the returned primitive value into the correct Boxed type.
/// Only returns the reference for non primitive types.
/// Returns null for void.
///
/// Since Dart doesn't know that this global reference is still used, it might
/// garbage collect it via `NativeFinalizer` thus making it invalid.
/// This passes the ownership to Java using `toPointer()`.
///
/// `toPointer` detaches the object from the `NativeFinalizer` and Java
/// will clean up the global reference afterwards.
///
/// For example `$r.toJInteger().reference.toPointer()` when the return
/// type is `integer`.
class _InterfaceReturnBox extends TypeVisitor<String> {
  const _InterfaceReturnBox();

  @override
  String visitNonPrimitiveType(ReferredType node) {
    // Casting is done to create a new global reference. The user might
    // use the original reference elsewhere and so the original object
    // should not be `setAsReleased`.
    return '(\$r as $_jObject?)?.as(const ${_jObjectTypePrefix}Type\$())'
        '.reference.toPointer() ?? $_jni.nullptr';
  }

  @override
  String visitPrimitiveType(PrimitiveType node) {
    if (node.name == 'void') {
      return '$_jni.nullptr';
    }
    return '\$r.toJ${node.boxedName}().reference.toPointer()';
  }
}

class _CallMethodName extends Visitor<Method, String> {
  const _CallMethodName();

  @override
  String visit(Method node) {
    if (node.isConstructor) {
      return 'globalEnv_NewObject';
    }
    final String type;
    if (node.returnType is PrimitiveType) {
      type = node.returnType.name.capitalize();
    } else {
      type = 'Object';
    }
    return 'globalEnv_Call${node.isStatic ? 'Static' : ''}${type}Method';
  }
}

class _OperatorGenerator extends Visitor<Method, void> {
  final Resolver resolver;
  final StringSink s;
  final Operator operator;

  _OperatorGenerator(this.resolver, this.s, {required this.operator});

  @override
  void visit(Method node) {
    final returnType = operator.returnsVoid
        ? 'void'
        : node.returnType.accept(_TypeGenerator(resolver));
    final paramsDef = node.params.accept(_ParamDef(resolver)).join(', ');
    final paramsCall = node.params.map((param) => param.finalName).join(', ');
    s.write('''
  $returnType operator ${operator.dartSymbol}($paramsDef) {
    ${operator.returnsVoid ? '' : 'return '}${node.finalName}($paramsCall);
  }
''');
  }
}

class _ComparatorGenerator extends Visitor<Method, void> {
  final Resolver resolver;
  final StringSink s;

  _ComparatorGenerator(this.resolver, this.s);

  @override
  void visit(Method node) {
    final paramsDef = node.params.accept(_ParamDef(resolver)).join(', ');
    final paramsCall = node.params.map((param) => param.finalName).join(', ');
    final name = node.finalName;
    s.write('''
  $_core.bool operator <($paramsDef) {
    return $name($paramsCall) < 0;
  }

  $_core.bool operator <=($paramsDef) {
    return $name($paramsCall) <= 0;
  }

  $_core.bool operator >($paramsDef) {
    return $name($paramsCall) > 0;
  }

  $_core.bool operator >=($paramsDef) {
    return $name($paramsCall) >= 0;
  }
''');
  }
}
