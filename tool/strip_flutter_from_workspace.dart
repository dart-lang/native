// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

// Pure `dart:*` script (no `package:` imports) so it can run before `pub get`.

import 'dart:collection';
import 'dart:io';

void main(List<String> args) {
  if (args.length > 1) {
    stderr.writeln(
      'Usage: dart tool/strip_flutter_from_workspace.dart [workspace-dir]',
    );
    exit(2);
  }

  final rootDir = args.isEmpty
      ? Directory.fromUri(Platform.script.resolve('../'))
      : Directory(args.single);
  final rootPubspec = File.fromUri(rootDir.uri.resolve('pubspec.yaml'));
  if (!rootPubspec.existsSync()) {
    stderr.writeln('Root pubspec.yaml not found at ${rootPubspec.path}');
    exit(1);
  }

  final originalContent = rootPubspec.readAsStringSync();
  final lineEnding = originalContent.contains('\r\n') ? '\r\n' : '\n';
  final hasTrailingNewline = originalContent.endsWith('\n');
  final lines = _splitLines(originalContent);

  final workspaceEntries = _parseRootWorkspace(lines);
  final membersByName = <String, _MemberPubspec>{};

  for (final entry in workspaceEntries) {
    final memberFile = File.fromUri(
      rootDir.uri.resolve('${entry.path}/pubspec.yaml'),
    );
    final member = _parseMemberPubspec(entry.path, memberFile);
    membersByName[member.name] = member;
  }

  final excludedPaths = _computeExcludedPaths(membersByName);
  final excludedLineIndices = {
    for (final entry in workspaceEntries)
      if (excludedPaths.contains(entry.path)) entry.lineIndex,
  };
  final rewritten = _rewriteRootPubspec(
    lines,
    excludedLineIndices,
    lineEnding: lineEnding,
    hasTrailingNewline: hasTrailingNewline,
  );

  if (rewritten == originalContent) {
    print('pubspec.yaml is already pure Dart; unchanged.');
    return;
  }

  rootPubspec.writeAsStringSync(rewritten);
  final sortedExcluded = excludedPaths.toList()..sort();
  if (sortedExcluded.isEmpty) {
    print(
      'Removed Flutter SDK constraint from root pubspec.yaml; '
      'no packages excluded.',
    );
    return;
  }
  print(
    'Excluded ${sortedExcluded.length} package(s) for standalone Dart: '
    '${sortedExcluded.join(', ')}',
  );
}

final class _MemberPubspec {
  final String path;
  final String name;
  final bool requiresFlutterSdk;
  final Set<String> dependencies;

  const _MemberPubspec({
    required this.path,
    required this.name,
    required this.requiresFlutterSdk,
    required this.dependencies,
  });
}

List<String> _splitLines(String content) {
  final rawLines = content.split('\n');
  if (rawLines.isNotEmpty && rawLines.last.isEmpty) {
    rawLines.removeLast();
  }
  return [
    for (final line in rawLines)
      line.endsWith('\r') ? line.substring(0, line.length - 1) : line,
  ];
}

List<({int lineIndex, String path})> _parseRootWorkspace(List<String> lines) {
  var inWorkspace = false;
  var foundWorkspace = false;
  final entries = <({int lineIndex, String path})>[];

  for (var i = 0; i < lines.length; i++) {
    final stripped = _stripYamlComment(lines[i]).trimRight();
    if (stripped.trim().isEmpty) continue;

    final indent = _indentation(stripped);
    if (indent == 0) {
      final kv = _splitKeyValue(stripped);
      inWorkspace = kv != null && kv.key == 'workspace';
      if (inWorkspace) {
        if (kv.value.isNotEmpty) {
          throw FormatException(
            'Unsupported inline `workspace:` value on line ${i + 1}: '
            '${kv.value}',
          );
        }
        foundWorkspace = true;
      }
      continue;
    }

    if (!inWorkspace) continue;

    final trimmed = stripped.trimLeft();
    if (trimmed.startsWith('- ')) {
      final rawPath = trimmed.substring(2).trim();
      final path = _normalizePosixPath(_unquote(rawPath));
      if (path.isNotEmpty) {
        entries.add((lineIndex: i, path: path));
      }
    }
  }

  if (!foundWorkspace) {
    stderr.writeln('No `workspace:` section found in root pubspec.yaml.');
    exit(1);
  }

  return entries;
}

_MemberPubspec _parseMemberPubspec(String pkgPath, File file) {
  if (!file.existsSync()) {
    stderr.writeln('Workspace member pubspec.yaml not found: ${file.path}');
    exit(1);
  }

  final lines = _splitLines(file.readAsStringSync());
  String? name;
  var hasEnvironmentFlutter = false;
  var hasFlutterSdkDep = false;
  final deps = <String>{};

  String? currentTopSection;
  int? sectionChildIndent;
  var inDependency = false;

  for (final line in lines) {
    final stripped = _stripYamlComment(line).trimRight();
    if (stripped.trim().isEmpty) continue;

    final indent = _indentation(stripped);
    final trimmed = stripped.trimLeft();

    if (indent == 0) {
      final kv = _splitKeyValue(trimmed);
      currentTopSection = kv?.key;
      sectionChildIndent = null;
      inDependency = false;
      if (kv != null && kv.key == 'name') {
        final parsedName = _unquote(kv.value);
        if (parsedName.isNotEmpty) {
          name = parsedName;
        }
      }
      continue;
    }

    if (currentTopSection == 'environment') {
      sectionChildIndent ??= indent;
      if (indent == sectionChildIndent) {
        final kv = _splitKeyValue(trimmed);
        if (kv != null && kv.key == 'flutter') {
          hasEnvironmentFlutter = true;
        }
      }
      continue;
    }

    if (currentTopSection != 'dependencies' &&
        currentTopSection != 'dev_dependencies') {
      continue;
    }

    sectionChildIndent ??= indent;
    if (indent == sectionChildIndent) {
      final kv = _splitKeyValue(trimmed);
      inDependency = kv != null;
      if (kv == null) continue;

      deps.add(kv.key);
      final inlineValue = kv.value.trim();
      if (inlineValue.startsWith('{') && inlineValue.endsWith('}')) {
        if (_parseFlowMap(inlineValue)['sdk'] == 'flutter') {
          hasFlutterSdkDep = true;
        }
      }
      continue;
    }

    if (indent > sectionChildIndent && inDependency) {
      final kv = _splitKeyValue(trimmed);
      if (kv != null && kv.key == 'sdk' && _unquote(kv.value) == 'flutter') {
        hasFlutterSdkDep = true;
      }
    }
  }

  if (name == null) {
    stderr.writeln('Missing top-level `name:` in ${file.path}');
    exit(1);
  }

  return _MemberPubspec(
    path: pkgPath,
    name: name,
    requiresFlutterSdk: hasEnvironmentFlutter || hasFlutterSdkDep,
    dependencies: deps,
  );
}

Set<String> _computeExcludedPaths(Map<String, _MemberPubspec> byName) {
  final dependents = <String, Set<String>>{};

  for (final member in byName.values) {
    for (final depName in member.dependencies) {
      final target = byName[depName];
      if (target != null) {
        dependents.putIfAbsent(target.path, () => {}).add(member.path);
      }
    }
  }

  final excluded = <String>{};
  final queue = Queue<String>();

  for (final member in byName.values) {
    if (member.requiresFlutterSdk) {
      excluded.add(member.path);
      queue.add(member.path);
    }
  }

  while (queue.isNotEmpty) {
    final current = queue.removeFirst();
    final reverseDeps = dependents[current];
    if (reverseDeps == null) continue;
    for (final dependent in reverseDeps) {
      if (excluded.add(dependent)) {
        queue.add(dependent);
      }
    }
  }

  return excluded;
}

String _rewriteRootPubspec(
  List<String> lines,
  Set<int> excludedLineIndices, {
  required String lineEnding,
  required bool hasTrailingNewline,
}) {
  final output = <String>[];
  String? currentTopSection;
  int? environmentFlutterIndent;

  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    if (excludedLineIndices.contains(i)) {
      final leadingSpaces = line.substring(0, _indentation(line));
      final trimmed = line.substring(leadingSpaces.length).trimRight();
      output.add('$leadingSpaces# $trimmed  # Excluded for standalone Dart.');
      continue;
    }

    final stripped = _stripYamlComment(line).trimRight();
    final isBlankOrComment = stripped.trim().isEmpty;

    if (!isBlankOrComment) {
      final indent = _indentation(stripped);
      final trimmed = stripped.trimLeft();
      if (indent == 0) {
        environmentFlutterIndent = null;
        final kv = _splitKeyValue(trimmed);
        currentTopSection = kv?.key;
      } else if (currentTopSection == 'environment') {
        if (environmentFlutterIndent != null) {
          if (indent > environmentFlutterIndent) {
            continue;
          }
          environmentFlutterIndent = null;
        }
        final kv = _splitKeyValue(trimmed);
        if (kv != null && kv.key == 'flutter') {
          environmentFlutterIndent = indent;
          continue;
        }
      }
    }

    output.add(line);
  }

  final joined = output.join(lineEnding);
  if (hasTrailingNewline && output.isNotEmpty) {
    return '$joined$lineEnding';
  }
  return joined;
}

int? _findUnquotedIndex(
  String text,
  bool Function(String text, int index) predicate,
) {
  var inSingleQuote = false;
  var inDoubleQuote = false;
  var escaped = false;

  for (var i = 0; i < text.length; i++) {
    final char = text[i];
    if (inDoubleQuote) {
      if (escaped) {
        escaped = false;
      } else if (char == r'\') {
        escaped = true;
      } else if (char == '"') {
        inDoubleQuote = false;
      }
      continue;
    }

    if (inSingleQuote) {
      if (char == "'") {
        if (i + 1 < text.length && text[i + 1] == "'") {
          i++;
        } else {
          inSingleQuote = false;
        }
      }
      continue;
    }

    if (char == '"') {
      inDoubleQuote = true;
    } else if (char == "'") {
      inSingleQuote = true;
    } else if (predicate(text, i)) {
      return i;
    }
  }
  return null;
}

String _stripYamlComment(String line) {
  final commentIndex = _findUnquotedIndex(
    line,
    (text, i) =>
        text[i] == '#' && (i == 0 || text[i - 1] == ' ' || text[i - 1] == '\t'),
  );
  return commentIndex == null ? line : line.substring(0, commentIndex);
}

int _indentation(String line) {
  var count = 0;
  while (count < line.length && line[count] == ' ') {
    count++;
  }
  return count;
}

({String key, String value})? _splitKeyValue(String text) {
  final colonIndex = _findUnquotedIndex(
    text,
    (s, i) =>
        s[i] == ':' &&
        (i + 1 == s.length || s[i + 1] == ' ' || s[i + 1] == '\t'),
  );
  if (colonIndex == null) return null;
  return (
    key: _unquote(text.substring(0, colonIndex)),
    value: text.substring(colonIndex + 1).trim(),
  );
}

Map<String, String> _parseFlowMap(String flowMapText) {
  assert(flowMapText.startsWith('{') && flowMapText.endsWith('}'));
  final inner = flowMapText.substring(1, flowMapText.length - 1).trim();
  if (inner.isEmpty) return const {};

  final result = <String, String>{};
  for (final part in _splitTopLevelCommas(inner)) {
    final kv = _splitKeyValue(part.trim());
    if (kv != null) {
      result[kv.key] = _unquote(kv.value);
    }
  }
  return result;
}

List<String> _splitTopLevelCommas(String text) {
  final parts = <String>[];
  var start = 0;
  var depth = 0;
  _findUnquotedIndex(text, (s, i) {
    final char = s[i];
    if (char == '{' || char == '[') {
      depth++;
    } else if (char == '}' || char == ']') {
      if (depth > 0) depth--;
    } else if (char == ',' && depth == 0) {
      parts.add(s.substring(start, i));
      start = i + 1;
    }
    return false;
  });
  parts.add(text.substring(start));
  return parts;
}

String _unquote(String value) {
  final trimmed = value.trim();
  if (trimmed.length >= 2) {
    if (trimmed.startsWith("'") && trimmed.endsWith("'")) {
      return trimmed.substring(1, trimmed.length - 1).replaceAll("''", "'");
    }
    if (trimmed.startsWith('"') && trimmed.endsWith('"')) {
      return trimmed
          .substring(1, trimmed.length - 1)
          .replaceAll(r'\"', '"')
          .replaceAll(r'\\', r'\');
    }
  }
  return trimmed;
}

String _normalizePosixPath(String rawPath) {
  final posix = rawPath.replaceAll(r'\', '/');
  final segments = <String>[];
  for (final segment in posix.split('/')) {
    if (segment.isEmpty || segment == '.') continue;
    if (segment == '..' && segments.isNotEmpty && segments.last != '..') {
      segments.removeLast();
    } else {
      segments.add(segment);
    }
  }
  return segments.join('/');
}
