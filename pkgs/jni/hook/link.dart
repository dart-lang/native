// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';

import 'package:hooks/hooks.dart';
import 'package:proguard_assets/proguard_assets.dart';
import 'package:record_use/record_use.dart';

const _typesLib = Library('package:jni/src/types.dart');
const _jClass = Class('JClass', _typesLib);
const _jClassForName = Method('forName', _jClass);

const _jClassMemberIds = Extension('JClassMemberIds', _typesLib);
const _constructorId = Method(
  'constructorId',
  _jClassMemberIds,
  isInstanceMember: true,
);
const _instanceMethodId = Method(
  'instanceMethodId',
  _jClassMemberIds,
  isInstanceMember: true,
);
const _staticMethodId = Method(
  'staticMethodId',
  _jClassMemberIds,
  isInstanceMember: true,
);
const _instanceFieldId = Method(
  'instanceFieldId',
  _jClassMemberIds,
  isInstanceMember: true,
);
const _staticFieldId = Method(
  'staticFieldId',
  _jClassMemberIds,
  isInstanceMember: true,
);

const _jniLib = Library('package:jni/src/jni.dart');
const _jniClass = Class('Jni', _jniLib);
const _jniFindClass = Method('findClass', _jniClass);

const _jImplementerLib = Library('package:jni/src/jimplementer.dart');
const _jImplementerExt = Extension('JImplementerExtension', _jImplementerLib);
const _jImplementerAdd = Method(
  'add',
  _jImplementerExt,
  isInstanceMember: true,
);

void main(List<String> args) async {
  await link(args, (input, output) async {
    if (!input.config.buildProguardAssets) {
      return;
    }

    final recordings = input.recordedUses;
    if (recordings == null) {
      return;
    }

    final rules = generateProguardRules(recordings);
    final rulesFile = input.outputDirectory.resolve('jni.pro');
    await File.fromUri(rulesFile).writeAsString(rules);

    output.assets.proguard.add(
      ProguardAsset(
        package: input.packageName,
        name: 'jni.pro',
        file: rulesFile,
      ),
    );
  });
}

/// Generates ProGuard/R8 `-keep` rules from `@RecordUse()` [recordings] of
/// `package:jni` lookup APIs.
///
/// Throws a [BuildError] if any recorded call received a non-constant argument
/// or was torn off, since automatic rule generation cannot safely keep those
/// targets. Callers performing genuinely dynamic lookups must use the
/// `*Dynamic` APIs on `JClass` / `Jni` and supply manual ProGuard/R8 rules.
String generateProguardRules(Recordings recordings) {
  final referencedClasses = <String>{};
  final wildcardClasses = <String>{};
  final implementedInterfaces = <String>{};
  final exactMembersByClass = <String, Set<String>>{};
  final nonConstantErrors = <String>[];

  // 1. Class-only lookups: JClass.forName(name).
  for (final call
      in recordings.calls[_jClassForName] ?? const <CallReference>[]) {
    switch (call) {
      case CallWithArguments(
        positionalArguments: [StringConstant(:final value)],
      ):
        final cls = _normalizeClassName(value);
        if (cls != null && !_isBootclasspathClass(cls)) {
          referencedClasses.add(cls);
        }
      default:
        nonConstantErrors.add(
          'JClass.forName requires a compile-time constant class name '
          '(use JClass.forNameDynamic with manual ProGuard rules for dynamic '
          'lookups).',
        );
    }
  }

  // 2. Raw JClassPtr lookups: Jni.findClass(name) -> keep entire class because
  //    callers may inspect members directly via JNIEnv.
  for (final call
      in recordings.calls[_jniFindClass] ?? const <CallReference>[]) {
    switch (call) {
      case CallWithArguments(
        positionalArguments: [StringConstant(:final value)],
      ):
        final cls = _normalizeClassName(value);
        if (cls != null && !_isBootclasspathClass(cls)) {
          referencedClasses.add(cls);
          wildcardClasses.add(cls);
        }
      default:
        nonConstantErrors.add(
          'Jni.findClass requires a compile-time constant class name '
          '(use Jni.findClassDynamic with manual ProGuard rules for dynamic '
          'lookups).',
        );
    }
  }

  // 3. Interface proxies: JImplementerExtension.add(binaryName, ...,
  //    required superInterfaces).
  for (final call
      in recordings.calls[_jImplementerAdd] ?? const <CallReference>[]) {
    switch (call) {
      case CallWithArguments(
        positionalArguments: [StringConstant(:final value), ...],
        namedArguments: {'superInterfaces': ListConstant(value: final entries)},
      ):
        final cls = _normalizeClassName(value);
        if (cls != null && !_isBootclasspathClass(cls)) {
          implementedInterfaces.add(cls);
          wildcardClasses.add(cls);
          referencedClasses.add(cls);
        }
        for (final entry in entries) {
          if (entry case StringConstant(:final value)) {
            final superCls = _normalizeClassName(value);
            if (superCls != null && !_isBootclasspathClass(superCls)) {
              implementedInterfaces.add(superCls);
              wildcardClasses.add(superCls);
              referencedClasses.add(superCls);
            }
          } else {
            nonConstantErrors.add(
              'JImplementer.add superInterfaces entries must be compile-time '
              'constant strings.',
            );
          }
        }
      default:
        nonConstantErrors.add(
          'JImplementer.add requires a compile-time constant binaryName and '
          'superInterfaces list.',
        );
    }
  }

  // 4. Member lookups: JClassMemberIds.*(className, ...).
  void recordMemberCalls(
    Method def,
    String apiName,
    (String, String)? Function(List<MaybeConstant> positional) parseArgs,
  ) {
    for (final call in recordings.calls[def] ?? const <CallReference>[]) {
      switch (call) {
        case CallWithArguments(:final positionalArguments):
          final parsed = parseArgs(positionalArguments);
          if (parsed == null) {
            nonConstantErrors.add(
              'JClass.$apiName requires compile-time constant arguments '
              '(use JClass.${apiName}Dynamic with manual ProGuard rules for '
              'dynamic lookups).',
            );
            continue;
          }
          final (rawClass, rule) = parsed;
          final cls = _normalizeClassName(rawClass);
          if (cls != null && !_isBootclasspathClass(cls)) {
            referencedClasses.add(cls);
            exactMembersByClass.putIfAbsent(cls, () => <String>{}).add(rule);
          }
        default:
          nonConstantErrors.add(
            'JClass.$apiName cannot be torn off; invoke directly with '
            'compile-time constant arguments or use JClass.${apiName}Dynamic.',
          );
      }
    }
  }

  recordMemberCalls(_constructorId, 'constructorId', (args) {
    if (args case [
      StringConstant(value: final className),
      StringConstant(value: final sig),
    ]) {
      return (
        className,
        _formatMethodRule('<init>', sig, isStatic: false, isCtor: true),
      );
    }
    return null;
  });

  recordMemberCalls(_instanceMethodId, 'instanceMethodId', (args) {
    if (args case [
      StringConstant(value: final className),
      StringConstant(value: final name),
      StringConstant(value: final sig),
    ]) {
      return (className, _formatMethodRule(name, sig, isStatic: false));
    }
    return null;
  });

  recordMemberCalls(_staticMethodId, 'staticMethodId', (args) {
    if (args case [
      StringConstant(value: final className),
      StringConstant(value: final name),
      StringConstant(value: final sig),
    ]) {
      return (className, _formatMethodRule(name, sig, isStatic: true));
    }
    return null;
  });

  recordMemberCalls(_instanceFieldId, 'instanceFieldId', (args) {
    if (args case [
      StringConstant(value: final className),
      StringConstant(value: final name),
      StringConstant(value: final sig),
    ]) {
      return (className, _formatFieldRule(name, sig, isStatic: false));
    }
    return null;
  });

  recordMemberCalls(_staticFieldId, 'staticFieldId', (args) {
    if (args case [
      StringConstant(value: final className),
      StringConstant(value: final name),
      StringConstant(value: final sig),
    ]) {
      return (className, _formatFieldRule(name, sig, isStatic: true));
    }
    return null;
  });

  if (nonConstantErrors.isNotEmpty) {
    final details = nonConstantErrors.map((e) => '- $e').join('\n');
    throw BuildError(
      message:
          'Found ${nonConstantErrors.length} non-constant JNI lookup(s) that '
          'cannot be statically analyzed for ProGuard/R8 keep rules:\n$details',
    );
  }

  final buffer = StringBuffer()
    ..writeln('# Auto-generated by package:jni link hook from @RecordUse data.')
    ..writeln('# Referenced non-platform classes: ${referencedClasses.length}')
    ..writeln('# Implemented proxy interfaces: ${implementedInterfaces.length}')
    ..writeln();

  final sortedClasses = referencedClasses.toList()..sort();
  for (final cls in sortedClasses) {
    if (wildcardClasses.contains(cls)) {
      buffer.writeln('-keep,includedescriptorclasses class $cls { *; }');
    } else {
      final members = exactMembersByClass[cls];
      if (members == null || members.isEmpty) {
        buffer.writeln('-keep class $cls');
      } else {
        buffer.writeln('-keep,includedescriptorclasses class $cls {');
        final sortedMembers = members.toList()..sort();
        for (final member in sortedMembers) {
          buffer.writeln('  $member');
        }
        buffer.writeln('}');
      }
    }
  }
  return buffer.toString();
}

String? _normalizeClassName(String raw) {
  var s = raw.trim();
  while (s.startsWith('[')) {
    s = s.substring(1);
  }
  if (s.startsWith('L') && s.endsWith(';') && s.length > 2) {
    s = s.substring(1, s.length - 1);
  } else if (s.length == 1 && 'VZBSCIJFD'.contains(s)) {
    return null;
  }
  if (s.isEmpty) return null;
  return s.replaceAll('/', '.');
}

bool _isBootclasspathClass(String dottedName) {
  return dottedName.startsWith('java.') ||
      dottedName.startsWith('javax.') ||
      dottedName.startsWith('android.') ||
      dottedName.startsWith('dalvik.');
}

String _formatFieldRule(
  String name,
  String descriptor, {
  required bool isStatic,
}) {
  final (type, nextIndex) = _parseDescriptor(descriptor, 0);
  if (nextIndex != descriptor.length) {
    throw FormatException('Trailing characters in JNI descriptor: $descriptor');
  }
  final prefix = isStatic ? 'static ' : '';
  return '$prefix$type $name;';
}

String _formatMethodRule(
  String name,
  String descriptor, {
  required bool isStatic,
  bool isCtor = false,
}) {
  if (!descriptor.startsWith('(')) {
    throw FormatException('Invalid JNI method descriptor: $descriptor');
  }
  var index = 1;
  final params = <String>[];
  while (index < descriptor.length && descriptor[index] != ')') {
    final (paramType, nextIndex) = _parseDescriptor(descriptor, index);
    params.add(paramType);
    index = nextIndex;
  }
  if (index >= descriptor.length || descriptor[index] != ')') {
    throw FormatException('Unterminated parameter list in $descriptor');
  }
  final (returnType, endIndex) = _parseDescriptor(descriptor, index + 1);
  if (endIndex != descriptor.length) {
    throw FormatException(
      'Trailing characters in JNI method descriptor: $descriptor',
    );
  }
  final joinedParams = params.join(', ');
  if (isCtor) {
    return '<init>($joinedParams);';
  }
  final prefix = isStatic ? 'static ' : '';
  return '$prefix$returnType $name($joinedParams);';
}

(String, int) _parseDescriptor(String descriptor, int start) {
  var dims = 0;
  var i = start;
  while (i < descriptor.length && descriptor[i] == '[') {
    dims++;
    i++;
  }
  if (i >= descriptor.length) {
    throw FormatException('Unexpected end of JNI descriptor: $descriptor');
  }
  final suffix = '[]' * dims;
  final ch = descriptor[i];
  return switch (ch) {
    'V' => ('void$suffix', i + 1),
    'Z' => ('boolean$suffix', i + 1),
    'B' => ('byte$suffix', i + 1),
    'C' => ('char$suffix', i + 1),
    'S' => ('short$suffix', i + 1),
    'I' => ('int$suffix', i + 1),
    'J' => ('long$suffix', i + 1),
    'F' => ('float$suffix', i + 1),
    'D' => ('double$suffix', i + 1),
    'L' => () {
      final semi = descriptor.indexOf(';', i + 1);
      if (semi == -1) {
        throw FormatException('Unterminated object type in $descriptor');
      }
      final name = descriptor.substring(i + 1, semi).replaceAll('/', '.');
      if (name.isEmpty) {
        throw FormatException('Empty object type in $descriptor');
      }
      return ('$name$suffix', semi + 1);
    }(),
    _ => throw FormatException(
      'Unknown JNI descriptor char "$ch" in $descriptor',
    ),
  };
}
