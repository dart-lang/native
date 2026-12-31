// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';

import 'package:json_schema/json_schema.dart';
import 'package:json_syntax_generator/json_syntax_generator.dart';
import 'package:test/test.dart';

void main() {
  test('ListDartType equality and hashing retain minItems', () {
    ListDartType create({bool isNullable = false, int? minItems}) =>
        ListDartType(
          itemType: const StringDartType(isNullable: false),
          isNullable: isNullable,
          minItems: minItems,
        );
    final value = create(minItems: 2);
    final equal = create(minItems: 2);
    expect(value, equal);
    expect(equal, value);
    expect(value.hashCode, equal.hashCode);
    final distinct = <ListDartType>{
      value,
      equal,
      create(),
      create(minItems: 1),
      create(isNullable: true, minItems: 2),
    };
    expect(distinct, hasLength(4));
    for (final other in distinct) {
      if (identical(other, value)) continue;
      expect(value, isNot(other));
      expect(other, isNot(value));
    }
  });

  test('generated minItems protect reads, writes, and validation', () async {
    final schema = JsonSchema.create({
      'definitions': {
        'Item': {
          'type': 'object',
          'properties': {
            'name': {'type': 'string'},
          },
          'required': ['name'],
        },
        'MinItemsSample': {
          'type': 'object',
          'properties': {
            'items': {
              'allOf': [
                {
                  'type': 'array',
                  'items': {r'$ref': '#/definitions/Item'},
                  'minItems': 1,
                },
                {
                  'type': 'array',
                  'items': {r'$ref': '#/definitions/Item'},
                  'minItems': 2,
                },
              ],
            },
            'optional_items': {
              'type': 'array',
              'items': {r'$ref': '#/definitions/Item'},
              'minItems': 1,
            },
            'tags': {
              'type': 'array',
              'items': {'type': 'string'},
              'minItems': 2,
            },
            'numbers': {
              'type': 'array',
              'items': {'type': 'integer'},
              'minItems': 1,
            },
            'paths': {
              'type': 'array',
              'items': {'type': 'string', 'pattern': r'^(\/|[A-Za-z]:)'},
              'minItems': 1,
            },
            'zero_min': {
              'type': 'array',
              'items': {'type': 'string'},
              'minItems': 0,
            },
          },
          'required': ['items', 'tags', 'numbers', 'paths', 'zero_min'],
        },
      },
    });
    final analyzed = SchemaAnalyzer(
      schema,
      publicSetters: ['MinItemsSample'],
    ).analyze();
    final generated = SyntaxGenerator(analyzed).generate();
    final directory = await Directory.systemTemp.createTemp('min_items_');
    addTearDown(() => directory.delete(recursive: true));
    final file = File.fromUri(directory.uri.resolve('check.dart'));
    await file.writeAsString('$generated\n$_checks');
    final result = await Process.run(Platform.resolvedExecutable, [file.path]);
    expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
  });
}

const _checks = r'''
void check(bool condition, String label) {
  if (!condition) throw StateError(label);
}

void rejects<T>(void Function() action, String label) {
  try {
    action();
  } catch (error) {
    if (error is T) return;
    rethrow;
  }
  throw StateError(label);
}

void main() {
  final a = ItemSyntax(name: 'a');
  final b = ItemSyntax(name: 'b');
  final sample = MinItemsSampleSyntax(
    items: [a, b],
    optionalItems: null,
    tags: ['x', 'y'],
    numbers: [1],
    paths: [Uri.file('/tmp/a')],
    zeroMin: [],
  );
  check(sample.validate().isEmpty, 'valid sample');
  check(sample.optionalItems == null, 'optional absent');
  sample.optionalItems = [a];
  check(sample.optionalItems!.length == 1 && sample.validate().isEmpty, 'optional valid');
  sample.optionalItems = null;
  check(sample.optionalItems == null && sample.validate().isEmpty, 'optional cleared');

  rejects<ArgumentError>(() => sample.items = [a], 'items setter minItems=2');
  check(sample.items.length == 2, 'invalid items setter must not mutate');
  rejects<ArgumentError>(() => sample.optionalItems = [], 'optionalItems setter minItems=1');
  check(sample.optionalItems == null, 'invalid optionalItems setter must not mutate');
  rejects<ArgumentError>(() => sample.tags = ['x'], 'tags setter minItems=2');
  rejects<ArgumentError>(() => sample.numbers = [], 'numbers setter minItems=1');
  rejects<ArgumentError>(() => sample.paths = [], 'paths setter minItems=1');

  rejects<ArgumentError>(
    () => MinItemsSampleSyntax(
      items: [a],
      optionalItems: null,
      tags: ['x', 'y'],
      numbers: [1],
      paths: [Uri.file('/tmp/a')],
      zeroMin: [],
    ),
    'constructor items minItems=2',
  );

  final baseJson = <String, Object?>{
    'items': [
      {'name': 'a'},
      {'name': 'b'},
    ],
    'tags': ['x', 'y'],
    'numbers': [1],
    'paths': ['/tmp/a'],
    'zero_min': <Object?>[],
  };
  for (final entry in <String, List<Object?>>{
    'items': [
      {'name': 'a'},
    ],
    'optional_items': [],
    'tags': ['x'],
    'numbers': [],
    'paths': [],
  }.entries) {
    final invalid = Map<String, Object?>.of(baseJson)..[entry.key] = entry.value;
    final parsed = MinItemsSampleSyntax.fromJson(invalid, path: ['root']);
    final errors = parsed.validate();
    check(errors.length == 1, 'expected 1 error for ${entry.key}: $errors');
    check(errors.single.contains('root.${entry.key}'), 'error path ${entry.key}: $errors');
    rejects<FormatException>(() {
      switch (entry.key) {
        case 'items':
          parsed.items;
        case 'optional_items':
          parsed.optionalItems;
        case 'tags':
          parsed.tags;
        case 'numbers':
          parsed.numbers;
        case 'paths':
          parsed.paths;
      }
    }, 'getter ${entry.key}');
  }
}
''';
