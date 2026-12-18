// Copyright (c) 2025, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'package:ffigen/src/code_generator/scope.dart';
import 'package:test/test.dart';

void main() {
  group('Namer', () {
    test('ordinary renaming', () {
      final namer = Namer({});
      expect(namer.add('foo', SymbolKind.field), 'foo');
      expect(namer.add('foo', SymbolKind.field), 'foo\$1');
      expect(namer.add('foo', SymbolKind.field), 'foo\$2');
      expect(namer.add('foo', SymbolKind.field), 'foo\$3');
    });

    test('keyword renaming', () {
      final namer = Namer({});
      expect(namer.add('for', SymbolKind.field), 'for\$');
      expect(namer.add('for', SymbolKind.field), 'for\$1');
      expect(namer.add('for', SymbolKind.field), 'for\$2');
      expect(namer.add('for', SymbolKind.field), 'for\$3');
    });

    test('unnamed renaming', () {
      final namer = Namer({});
      expect(namer.add('', SymbolKind.field), 'unnamed');
      expect(namer.add('', SymbolKind.field), 'unnamed\$1');
      expect(namer.add('', SymbolKind.field), 'unnamed\$2');
      expect(namer.add('', SymbolKind.field), 'unnamed\$3');
    });

    test('mark used', () {
      final namer = Namer({'foo', 'bar'});
      namer.markUsed('baz');

      expect(namer.add('foo', SymbolKind.field), 'foo\$1');
      expect(namer.add('bar', SymbolKind.field), 'bar\$1');
      expect(namer.add('baz', SymbolKind.field), 'baz\$1');
      expect(namer.add('blah', SymbolKind.field), 'blah');
    });

    test('cSafeName', () {
      final namer = Namer({});
      expect(Namer.cSafeName(namer.add('foo', SymbolKind.field)), 'foo');
      expect(Namer.cSafeName(namer.add('foo', SymbolKind.field)), 'foo_1');
      expect(Namer.cSafeName(namer.add('foo', SymbolKind.field)), 'foo_2');
      expect(Namer.cSafeName(namer.add('foo', SymbolKind.field)), 'foo_3');
    });

    test('stringLiteral', () {
      final namer = Namer({});
      expect(Namer.stringLiteral(namer.add('foo', SymbolKind.field)), 'foo');
      expect(
        Namer.stringLiteral(namer.add('foo', SymbolKind.field)),
        'foo\\\$1',
      );
      expect(
        Namer.stringLiteral(namer.add('foo', SymbolKind.field)),
        'foo\\\$2',
      );
      expect(
        Namer.stringLiteral(namer.add('foo', SymbolKind.field)),
        'foo\\\$3',
      );
    });

    test('keywords', () {
      List<String> names(String name, SymbolKind kind) {
        final namer = Namer({});
        return [
          namer.add(name, kind),
          namer.add(name, kind),
          namer.add(name, kind),
        ];
      }

      // Not a keyword.
      expect(names('foo', SymbolKind.field), ['foo', 'foo\$1', 'foo\$2']);
      expect(names('foo', SymbolKind.method), ['foo', 'foo\$1', 'foo\$2']);
      expect(names('foo', SymbolKind.klass), ['foo', 'foo\$1', 'foo\$2']);
      expect(names('foo', SymbolKind.lib), ['foo', 'foo\$1', 'foo\$2']);

      // Keyword never allowed as a symbol.
      expect(names('for', SymbolKind.field), ['for\$', 'for\$1', 'for\$2']);
      expect(names('for', SymbolKind.method), ['for\$', 'for\$1', 'for\$2']);
      expect(names('for', SymbolKind.klass), ['for\$', 'for\$1', 'for\$2']);
      expect(names('for', SymbolKind.lib), ['for\$', 'for\$1', 'for\$2']);

      // Keyword allowed as methods or fields.
      expect(names('get', SymbolKind.field), ['get', 'get\$1', 'get\$2']);
      expect(names('get', SymbolKind.method), ['get', 'get\$1', 'get\$2']);
      expect(names('get', SymbolKind.klass), ['get\$', 'get\$1', 'get\$2']);
      expect(names('get', SymbolKind.lib), ['get\$', 'get\$1', 'get\$2']);
    });
  });

  group('Scope', () {
    test('parenting', () {
      final root = Scope.createRoot('root');
      final parent = root.addChild('parent');
      final child = parent.addChild('child');
      final uncle = root.addChild('uncle');

      final rootSymbol = Symbol('foo', SymbolKind.field);
      final parentSymbol = Symbol('foo', SymbolKind.field);
      final childSymbol = Symbol('foo', SymbolKind.field);
      final uncleSymbol = Symbol('foo', SymbolKind.field);

      root.add(rootSymbol);
      parent.add(parentSymbol);
      child.add(childSymbol);
      uncle.add(uncleSymbol);

      root.fillNames();
      expect(rootSymbol.name, 'foo');
      expect(parentSymbol.name, 'foo\$1');
      expect(childSymbol.name, 'foo\$2');
      expect(uncleSymbol.name, 'foo\$1');
    });

    test('addPrivate', () {
      final root = Scope.createRoot('root');
      root.fillNames();
      expect(root.addPrivate('_foo'), '_foo');
      expect(root.addPrivate('_foo'), '_foo\$1');
      expect(root.addPrivate('_foo'), '_foo\$2');
    });

    test('preUsedNames', () {
      final root = Scope.createRoot('root');
      final parent = root.addChild('parent', preUsedNames: {'bar'});
      final child = parent.addChild('child');
      final uncle = root.addChild('uncle');

      final parentSymbol = Symbol('bar', SymbolKind.field);
      final childSymbol = Symbol('bar', SymbolKind.field);
      final uncleSymbol = Symbol('bar', SymbolKind.field);

      parent.add(parentSymbol);
      child.add(childSymbol);
      uncle.add(uncleSymbol);

      root.fillNames();
      expect(parentSymbol.name, 'bar\$1');
      expect(childSymbol.name, 'bar\$2');
      expect(uncleSymbol.name, 'bar');
    });
    test('inheritTypeNamesOnly', () {
      final root = Scope.createRoot('root');
      final typesOnly = root.addChild('typesOnly', inheritTypeNamesOnly: true);
      final grandchild = typesOnly.addChild('grandchild');
      final normal = root.addChild('normal');

      final rootType = Symbol('Foo', SymbolKind.klass);
      final rootPrefix = Symbol('ffi', SymbolKind.lib);
      final rootFunc = Symbol('bar', SymbolKind.method);
      final rootGlobal = Symbol('baz', SymbolKind.field);
      final rootPrivate = Symbol('_qux', SymbolKind.field);
      root
        ..add(rootType)
        ..add(rootPrefix)
        ..add(rootFunc)
        ..add(rootGlobal)
        ..add(rootPrivate);

      Symbol field(String name) => Symbol(name, SymbolKind.field);
      final typesOnlyFields = [
        field('Foo'),
        field('ffi'),
        field('bar'),
        field('_qux'),
      ];
      final typesOnlyGlobal = field('baz');
      final grandchildFields = [field('Foo'), field('bar')];
      final normalFields = [field('Foo'), field('bar')];
      typesOnlyFields.forEach(typesOnly.add);
      typesOnly.add(typesOnlyGlobal);
      grandchildFields.forEach(grandchild.add);
      normalFields.forEach(normal.add);

      root.fillNames();

      // Type names and import prefixes are still avoided...
      expect(typesOnlyFields[0].name, 'Foo\$1');
      expect(typesOnlyFields[1].name, 'ffi\$1');
      // ...as are private names, which may be internal helpers...
      expect(typesOnlyFields[3].name, '_qux\$1');
      // ...but public functions and variables in the parent are not.
      expect(typesOnlyFields[2].name, 'bar');
      expect(typesOnlyGlobal.name, 'baz');
      // Grandchildren inherit all names from the types-only scope itself, and
      // the type names from further up.
      expect(grandchildFields[0].name, 'Foo\$2');
      expect(grandchildFields[1].name, 'bar\$1');
      // Normal children are unaffected.
      expect(normalFields[0].name, 'Foo\$1');
      expect(normalFields[1].name, 'bar\$1');
      // Parent names never change.
      expect(rootType.name, 'Foo');
      expect(rootFunc.name, 'bar');
    });

    test('inheritTypeNamesOnly keeps private names', () {
      // Private names can be internal helpers that generated code refers to,
      // so types-only scopes must avoid them wherever they come from.
      final root = Scope.createRoot('root');
      final parent = root.addChild(
        'parent',
        preUsedNames: {'_reserved'},
        inheritTypeNamesOnly: true,
      );
      final child = parent.addChild('child', inheritTypeNamesOnly: true);
      final privateGlobal = Symbol('_helper', SymbolKind.field);
      final publicGlobal = Symbol('bar', SymbolKind.field);
      parent
        ..add(privateGlobal)
        ..add(publicGlobal);

      final reserved = Symbol('_reserved', SymbolKind.field);
      final helper = Symbol('_helper', SymbolKind.field);
      final publicField = Symbol('bar', SymbolKind.field);
      child
        ..add(reserved)
        ..add(helper)
        ..add(publicField);

      root.fillNames();

      // A private name that the parent only reserved up front is avoided...
      expect(reserved.name, '_reserved\$1');
      // ...as is a private symbol the parent defined...
      expect(helper.name, '_helper\$1');
      // ...but a public non-type name isn't.
      expect(publicField.name, 'bar');
    });
  });
}
