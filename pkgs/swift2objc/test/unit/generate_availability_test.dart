// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'package:swift2objc/src/ast/ast.dart';
import 'package:swift2objc/src/config.dart';
import 'package:swift2objc/src/generator/generate_class.dart';
import 'package:swift2objc/src/generator/generate_extension.dart';
import 'package:swift2objc/src/generator/utils.dart';
import 'package:test/test.dart';

class _TestDeclaration extends AstNode
    implements InnerNestableDeclaration, OuterNestableDeclaration {
  @override
  final String id = 'test';

  @override
  final String name = 'Test';

  @override
  final InputConfig? source = null;

  @override
  final int? lineNumber = null;

  @override
  final List<AvailabilityInfo> availability;

  @override
  OuterNestableDeclaration? nestingParent;

  @override
  List<InnerNestableDeclaration> nestedDeclarations = const [];

  _TestDeclaration(this.availability, {this.nestingParent});
}

AvailabilityVersion _v(int major, [int? minor, int? patch]) =>
    AvailabilityVersion(major: major, minor: minor, patch: patch);

AvailabilityInfo _info(
  String domain, {
  bool unavailable = false,
  AvailabilityVersion? introduced,
  AvailabilityVersion? deprecated,
  AvailabilityVersion? obsoleted,
}) => AvailabilityInfo(
  domain: domain,
  unavailable: unavailable,
  introduced: introduced,
  deprecated: deprecated,
  obsoleted: obsoleted,
);

void main() {
  group('generateAvailability', () {
    test('returns empty list when declaration has no availability', () {
      expect(generateAvailability(_TestDeclaration([]), parent: null), isEmpty);
    });

    test('sorts @available annotations deterministically', () {
      final macOs = _info(
        'macOS',
        introduced: _v(12, 0),
        deprecated: _v(14, 0),
      );
      final ios = _info('iOS', introduced: _v(15, 1, 2));
      final wildcard = _info('*', unavailable: true);

      const expected = [
        '@available(*, unavailable)',
        '@available(iOS, introduced: 15.1.2)',
        '@available(macOS, introduced: 12.0, deprecated: 14.0)',
      ];

      expect(
        generateAvailability(
          _TestDeclaration([macOs, ios, wildcard]),
          parent: null,
        ),
        expected,
      );
      expect(
        generateAvailability(
          _TestDeclaration([ios, wildcard, macOs]),
          parent: null,
        ),
        expected,
      );
      expect(
        generateAvailability(
          _TestDeclaration([wildcard, macOs, ios]),
          parent: null,
        ),
        expected,
      );
    });

    test('omits introduced older than or equal to enclosing introduced', () {
      final parent = _TestDeclaration([
        _info('iOS', introduced: _v(16, 0)),
        _info('macOS', introduced: _v(13, 0, 0)),
      ]);
      final decl = _TestDeclaration([
        _info('iOS', introduced: _v(8, 0)),
        _info('macOS', introduced: _v(13)),
        _info('tvOS', introduced: _v(9, 0)),
      ]);

      expect(generateAvailability(decl, parent: parent), [
        '@available(tvOS, introduced: 9.0)',
      ]);
    });

    test('keeps introduced strictly newer than enclosing introduced', () {
      final parent = _TestDeclaration([
        _info('iOS', introduced: _v(16, 0)),
        _info('macOS', introduced: _v(13, 0)),
      ]);
      final decl = _TestDeclaration([
        _info('iOS', introduced: _v(16, 1)),
        _info('macOS', introduced: _v(13, 0, 1)),
      ]);

      expect(generateAvailability(decl, parent: parent), [
        '@available(iOS, introduced: 16.1)',
        '@available(macOS, introduced: 13.0.1)',
      ]);
    });

    test('drops older introduced while keeping deprecated and obsoleted', () {
      final parent = _TestDeclaration([_info('macOS', introduced: _v(15, 0))]);
      final decl = _TestDeclaration([
        _info(
          'macOS',
          introduced: _v(10, 10),
          deprecated: _v(12, 0),
          obsoleted: _v(14, 0),
        ),
      ]);

      expect(generateAvailability(decl, parent: parent), [
        '@available(macOS, deprecated: 12.0, obsoleted: 14.0)',
      ]);
    });

    test('filters redundant deprecated and obsoleted against enclosing', () {
      final parent = _TestDeclaration([
        _info(
          'macOS',
          introduced: _v(12, 0),
          deprecated: _v(14, 0),
          obsoleted: _v(15, 0),
        ),
      ]);

      expect(
        generateAvailability(
          _TestDeclaration([
            _info(
              'macOS',
              introduced: _v(12, 0),
              deprecated: _v(14, 0),
              obsoleted: _v(16, 0),
            ),
          ]),
          parent: parent,
        ),
        isEmpty,
      );

      expect(
        generateAvailability(
          _TestDeclaration([
            _info(
              'macOS',
              introduced: _v(12, 0),
              deprecated: _v(13, 0),
              obsoleted: _v(14, 5),
            ),
          ]),
          parent: parent,
        ),
        ['@available(macOS, deprecated: 13.0, obsoleted: 14.5)'],
      );
    });

    test('drops redundant introduced while keeping inner unavailable', () {
      final parent = _TestDeclaration([_info('iOS', introduced: _v(100))]);
      final decl = _TestDeclaration([
        _info('iOS', unavailable: true, introduced: _v(100)),
      ]);

      expect(generateAvailability(decl, parent: parent), [
        '@available(iOS, unavailable)',
      ]);
    });

    test('omits annotations for domains unavailable on enclosing scope', () {
      final parent = _TestDeclaration([_info('macOS', unavailable: true)]);
      final decl = _TestDeclaration([
        _info('macOS', introduced: _v(15, 0), deprecated: _v(16, 0)),
        _info('iOS', introduced: _v(15, 0)),
      ]);

      expect(generateAvailability(decl, parent: parent), [
        '@available(iOS, introduced: 15.0)',
      ]);
    });

    test(
      'omits all annotations when enclosing is unconditionally unavailable',
      () {
        final parent = _TestDeclaration([_info('*', unavailable: true)]);
        final decl = _TestDeclaration([
          _info('iOS', introduced: _v(15, 0)),
          _info('macOS', introduced: _v(15, 0)),
        ]);

        expect(generateAvailability(decl, parent: parent), isEmpty);
      },
    );

    test('walks multi-level ancestors via parent and nestingParent', () {
      final grandparent = _TestDeclaration([
        _info('macOS', introduced: _v(13, 0), deprecated: _v(14, 5)),
        _info('iOS', introduced: _v(16, 0)),
      ]);
      final parent = _TestDeclaration([
        _info('macOS', introduced: _v(14, 0), deprecated: _v(15, 0)),
      ], nestingParent: grandparent);
      final member = _TestDeclaration([
        _info('macOS', introduced: _v(13, 5), deprecated: _v(14, 8)),
        _info('iOS', introduced: _v(15, 0)),
        _info('tvOS', introduced: _v(12, 0)),
      ]);

      expect(generateAvailability(member, parent: parent), [
        '@available(tvOS, introduced: 12.0)',
      ]);
    });

    test(
      'omits all annotations when an ancestor is unconditionally unavailable',
      () {
        final grandparent = _TestDeclaration([_info('*', unavailable: true)]);
        final parent = _TestDeclaration([
          _info('macOS', introduced: _v(13, 0)),
        ], nestingParent: grandparent);
        final member = _TestDeclaration([
          _info('macOS', introduced: _v(15, 0)),
        ]);

        expect(generateAvailability(member, parent: parent), isEmpty);
      },
    );
  });

  group('enclosing availability propagation', () {
    test('generateExtension omits older member availability', () {
      final target = ClassDeclaration(
        id: 'Target',
        name: 'TargetWrapper',
        source: null,
        availability: [_info('macOS', introduced: _v(13, 0))],
      );
      final ext = ExtensionDeclaration(
        id: 'Target_ext',
        name: 'TargetWrapper',
        source: null,
        availability: target.availability,
        extendedType: target.asDeclaredType,
        methods: [
          MethodDeclaration(
            id: 'm1',
            name: 'olderMethod',
            source: null,
            returnType: voidType,
            params: [],
            availability: [
              _info('macOS', introduced: _v(10, 10)),
              _info('tvOS', introduced: _v(9, 0)),
            ],
            hasObjCAnnotation: true,
          ),
        ],
        properties: [
          PropertyDeclaration(
            id: 'p1',
            name: 'olderProp',
            source: null,
            type: intType,
            availability: [_info('macOS', introduced: _v(10, 10))],
            hasObjCAnnotation: true,
          ),
        ],
        initializers: [
          InitializerDeclaration(
            id: 'i1',
            source: null,
            params: [],
            availability: [_info('macOS', introduced: _v(10, 10))],
            isOverriding: false,
            isFailable: false,
            throws: false,
            async: false,
            hasObjCAnnotation: true,
          ),
        ],
      );

      final output = generateExtension(ext).join('\n');
      expect(output, contains('@available(macOS, introduced: 13.0)'));
      expect(output, contains('@available(tvOS, introduced: 9.0)'));
      expect(output, isNot(contains('10.10')));
    });

    test('generateClass propagates enclosing availability across nesting', () {
      final inner = ClassDeclaration(
        id: 'Inner',
        name: 'InnerWrapper',
        source: null,
        availability: [
          _info('macOS', introduced: _v(12, 0)),
          _info('iOS', introduced: _v(17, 0)),
        ],
        methods: [
          MethodDeclaration(
            id: 'm1',
            name: 'deepOlder',
            source: null,
            returnType: voidType,
            params: [],
            availability: [
              _info('macOS', introduced: _v(10, 15)),
              _info('iOS', introduced: _v(16, 0)),
            ],
            hasObjCAnnotation: true,
          ),
          MethodDeclaration(
            id: 'm2',
            name: 'deepNewer',
            source: null,
            returnType: voidType,
            params: [],
            availability: [_info('macOS', introduced: _v(14, 0))],
            hasObjCAnnotation: true,
          ),
        ],
        hasObjCAnnotation: true,
      );
      final outer = ClassDeclaration(
        id: 'Outer',
        name: 'OuterWrapper',
        source: null,
        availability: [_info('macOS', introduced: _v(13, 0))],
        nestedDeclarations: [inner],
        hasObjCAnnotation: true,
      );
      outer.nestedDeclarations.fillNestingParents(outer);

      final output = generateClass(outer).join('\n');
      expect(output, contains('@available(macOS, introduced: 13.0)'));
      expect(output, contains('@available(iOS, introduced: 17.0)'));
      expect(output, contains('@available(macOS, introduced: 14.0)'));
      expect(output, isNot(contains('12.0')));
      expect(output, isNot(contains('10.15')));
      expect(output, isNot(contains('16.0')));
    });
  });
}
