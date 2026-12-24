// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

/// Checks the spelling of doc comments (`///`) and Markdown files.
///
/// A word is accepted if it is in `tool/spelling_allowlist.txt`. Code (fenced
/// blocks, `inline code`, `[references]`, URLs, and HTML tags) is ignored.
/// `tool/spelling_denylist.txt` lists phrases that are spelled correctly, but
/// shouldn't be used, such as "Objective C". It has one `regex => replacement`
/// per line.
///
/// To approve new words, run with `--update-allowlist`.
library;

import 'dart:io';

import 'package:args/args.dart';

import 'src/file_filters.dart';

final _allowlistFile = File.fromUri(
  Platform.script.resolve('spelling_allowlist.txt'),
);
final _denylistFile = File.fromUri(
  Platform.script.resolve('spelling_denylist.txt'),
);

void main(List<String> arguments) {
  final parser = ArgParser()
    ..addFlag(
      'set-exit-if-changed',
      negatable: false,
      help: 'Return a non-zero exit code if any problems were found.',
    )
    ..addFlag(
      'update-allowlist',
      negatable: false,
      help: 'Add all unknown words to tool/spelling_allowlist.txt.',
    )
    ..addFlag(
      'help',
      abbr: 'h',
      negatable: false,
      help: 'Prints this help message.',
    );
  final argResults = parser.parse(arguments);
  if (argResults['help'] as bool) {
    print('Usage: dart tool/spelling.dart [options] [directories or files]');
    print(parser.usage);
    return;
  }

  final allowlist = _readLines(_allowlistFile).toSet();
  final denylist = [
    for (final line in _readLines(_denylistFile))
      if (line.split('=>') case [final pattern, final replacement])
        (RegExp(pattern.trim()), replacement.trim()),
  ];

  final unknownWords = <String>{};
  var problems = 0;
  for (final file in _findFiles(
    argResults.rest.isEmpty ? ['.'] : argResults.rest,
  )) {
    for (final (:number, :text) in extractProse(
      file.path,
      file.readAsStringSync(),
    )) {
      for (final (pattern, replacement) in denylist) {
        for (final match in pattern.allMatches(text)) {
          print(
            '${file.path}:$number: "${match.group(0)}" should be '
            '"$replacement"',
          );
          problems++;
        }
      }
      for (final word in wordsIn(text)) {
        if (allowlist.contains(word.toLowerCase())) continue;
        unknownWords.add(word.toLowerCase());
        print('${file.path}:$number: unknown word "$word"');
        problems++;
      }
    }
  }

  if (argResults['update-allowlist'] as bool) {
    _writeAllowlist({...allowlist, ...unknownWords});
    print('Added ${unknownWords.length} words to ${_allowlistFile.path}');
    return;
  }
  if (problems > 0) {
    print(
      '\nFound $problems problems. If a word is correct, run '
      '`dart tool/spelling.dart --update-allowlist` to approve it.',
    );
    if (argResults['set-exit-if-changed'] as bool) exit(1);
  }
}

/// Lines of [file], without blank lines and `#` comments.
Iterable<String> _readLines(File file) => file
    .readAsLinesSync()
    .map((line) => line.trim())
    .where((line) => line.isNotEmpty && !line.startsWith('#'));

void _writeAllowlist(Set<String> words) {
  final header = _allowlistFile
      .readAsLinesSync()
      .takeWhile((line) => line.startsWith('#') || line.trim().isEmpty)
      .join('\n');
  _allowlistFile.writeAsStringSync(
    '$header\n${(words.toList()..sort()).join('\n')}\n',
  );
}

Iterable<File> _findFiles(List<String> paths) sync* {
  for (final path in paths) {
    if (FileSystemEntity.isFileSync(path)) {
      yield File(path);
      continue;
    }
    for (final entity in Directory(path).listSync(recursive: true)) {
      if (entity is! File || isIgnored(entity.path)) continue;
      if (!entity.path.endsWith('.dart') && !entity.path.endsWith('.md')) {
        continue;
      }
      if (entity.path.endsWith('.dart') &&
          fileIsGenerated(entity.readAsStringSync(), entity.path)) {
        continue;
      }
      yield entity;
    }
  }
}

/// The prose lines of a `.dart` file (only the `///` comments) or a `.md` file
/// (every line), with code removed. Each line is paired with its line number.
///
/// This doesn't parse the file, so it's not 100% accurate.
List<({int number, String text})> extractProse(String path, String contents) {
  final isDart = path.endsWith('.dart');
  final result = <({int number, String text})>[];
  var inCodeBlock = false;
  var number = 0;
  for (final line in contents.split('\n')) {
    number++;
    var text = line.trim();
    if (isDart) {
      if (!text.startsWith('///')) {
        inCodeBlock = false;
        continue;
      }
      text = text.substring(3).trim();
    }
    if (text.startsWith('```') || text.startsWith('~~~')) {
      inCodeBlock = !inCodeBlock;
      continue;
    }
    if (inCodeBlock) continue;
    text = text
        .replaceAll(RegExp(r'`[^`]*`'), ' ') // Inline code.
        .replaceAllMapped(RegExp(r'\[([^\]]*)\]\([^)]*\)'), (m) => m[1]!)
        .replaceAll(RegExp(r'\[[^\]]*\]'), ' ') // [references]
        .replaceAll(RegExp(r'<[^>]*>'), ' ') // HTML tags.
        .replaceAll(RegExp(r'https?://\S+'), ' ');
    result.add((number: number, text: text));
  }
  return result;
}

/// The words in [text] that should be spell checked.
///
/// Identifiers (camelCase, snake_case, or containing digits), acronyms
/// (ALL CAPS) and single letters are skipped.
Iterable<String> wordsIn(String text) sync* {
  for (final match in RegExp(r"\w+(?:'[A-Za-z]+)*").allMatches(text)) {
    var word = match.group(0)!;
    if (RegExp(r'[\d_]').hasMatch(word)) continue;
    if (word.endsWith("'s")) word = word.substring(0, word.length - 2);
    if (word.length < 2) continue;
    if (word == word.toUpperCase()) continue;
    if (RegExp('[a-z][A-Z]').hasMatch(word)) continue;
    yield word;
  }
}
