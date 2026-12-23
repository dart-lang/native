// Copyright (c) 2024, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';
import 'package:path/path.dart' as path;
import '../ast/ast.dart';

String generateParameters(List<Parameter> params, {bool isOperator = false}) {
  return params
      .map((param) {
        final String labels;
        if (isOperator) {
          labels = param.internalName ?? param.name;
        } else if (param.internalName != null) {
          labels = '${param.name} ${param.internalName}';
        } else {
          labels = param.name;
        }

        return '$labels: ${param.type.swiftType}';
      })
      .join(', ');
}

extension Indentation on Iterable<String> {
  Iterable<String> indent([int count = 1]) {
    assert(count >= 0);
    final indentation = '  ' * count;
    return map((line) => line.isEmpty ? '' : '$indentation$line');
  }
}

void outputNextToFile({required String filePath, required String content}) {
  final segments = path.split(filePath);
  segments.removeLast();
  segments.add('output.swift');
  final outputPath = path.joinAll(segments);

  File(outputPath).writeAsStringSync(content);
}

String generateAnnotations(Declaration decl) {
  final annotations = StringBuffer();
  if (decl is CanAsync && (decl as CanAsync).async) {
    annotations.write('async ');
  }
  if (decl is CanThrow && (decl as CanThrow).throws) {
    annotations.write('throws ');
  }
  return annotations.toString();
}

List<String> generateAvailability(
  Declaration decl, {
  required Declaration? parent,
}) {
  if (decl.availability.isEmpty) return const [];

  final enclosingByDomain = <String, AvailabilityInfo>{};
  var ancestor = parent;
  while (ancestor != null) {
    if (ancestor.isUnconditionallyUnavailable) {
      return const [];
    }
    _mergeAvailabilityByDomain(enclosingByDomain, ancestor.availability);
    ancestor = ancestor is InnerNestableDeclaration
        ? ancestor.nestingParent
        : null;
  }

  return [
    for (final info in decl.availability)
      if (_filterAvailabilityInfo(info, enclosingByDomain[info.domain])
          case final filtered?)
        _generateAvailabilityInfo(filtered),
  ]..sort();
}

void _mergeAvailabilityByDomain(
  Map<String, AvailabilityInfo> merged,
  List<AvailabilityInfo> availability,
) {
  for (final info in availability) {
    final existing = merged[info.domain];
    merged[info.domain] = existing == null
        ? info
        : AvailabilityInfo(
            domain: info.domain,
            unavailable: existing.unavailable || info.unavailable,
            introduced: _maxVersion(existing.introduced, info.introduced),
            deprecated: _minVersion(existing.deprecated, info.deprecated),
            obsoleted: _minVersion(existing.obsoleted, info.obsoleted),
          );
  }
}

AvailabilityInfo? _filterAvailabilityInfo(
  AvailabilityInfo info,
  AvailabilityInfo? enclosing,
) {
  if (enclosing?.unavailable ?? false) return null;

  final introduced = _filterVersion(
    info.introduced,
    enclosing?.introduced,
    keepNewer: true,
  );
  final deprecated = _filterVersion(
    info.deprecated,
    enclosing?.deprecated,
    keepNewer: false,
  );
  final obsoleted = _filterVersion(
    info.obsoleted,
    enclosing?.obsoleted,
    keepNewer: false,
  );

  if (!info.unavailable &&
      introduced == null &&
      deprecated == null &&
      obsoleted == null) {
    return null;
  }

  return AvailabilityInfo(
    domain: info.domain,
    unavailable: info.unavailable,
    introduced: introduced,
    deprecated: deprecated,
    obsoleted: obsoleted,
  );
}

AvailabilityVersion? _filterVersion(
  AvailabilityVersion? version,
  AvailabilityVersion? enclosing, {
  required bool keepNewer,
}) {
  if (version == null || enclosing == null) return version;
  final cmp = version.compareTo(enclosing);
  return (keepNewer ? cmp > 0 : cmp < 0) ? version : null;
}

AvailabilityVersion? _maxVersion(
  AvailabilityVersion? a,
  AvailabilityVersion? b,
) {
  if (a == null) return b;
  if (b == null) return a;
  return a.compareTo(b) >= 0 ? a : b;
}

AvailabilityVersion? _minVersion(
  AvailabilityVersion? a,
  AvailabilityVersion? b,
) {
  if (a == null) return b;
  if (b == null) return a;
  return a.compareTo(b) <= 0 ? a : b;
}

String _generateAvailabilityInfo(AvailabilityInfo info) =>
    '@available(${_generateAvailabilityInfoList(info).join(', ')})';

Iterable<String> _generateAvailabilityInfoList(AvailabilityInfo info) => [
  info.domain,
  info.unavailable ? 'unavailable' : null,
  _generateAvailabilityVersion(info.introduced, 'introduced'),
  _generateAvailabilityVersion(info.deprecated, 'deprecated'),
  _generateAvailabilityVersion(info.obsoleted, 'obsoleted'),
].nonNulls;

String? _generateAvailabilityVersion(AvailabilityVersion? v, String key) =>
    v == null ? null : '$key: $v';
