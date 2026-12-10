// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'package:swift2objc/src/ast/_core/shared/parameter.dart';
import 'package:swift2objc/src/ast/declarations/built_in/built_in_declaration.dart';
import 'package:swift2objc/src/transformer/_core/objc_selector.dart';
import 'package:test/test.dart';

Parameter _p(String name) => Parameter(name: name, type: intType);

void main() {
  group('computeObjCMethodSelector', () {
    test('zero parameters', () {
      expect(
        computeObjCMethodSelector(
          baseName: 'foo',
          params: const [],
          throws: false,
          async: false,
        ),
        'foo',
      );
      expect(
        computeObjCMethodSelector(
          baseName: 'foo',
          params: const [],
          throws: true,
          async: false,
        ),
        'fooAndReturnError:',
      );
      expect(
        computeObjCMethodSelector(
          baseName: 'foo',
          params: const [],
          throws: false,
          async: true,
        ),
        'fooWithCompletionHandler:',
      );
      expect(
        computeObjCMethodSelector(
          baseName: 'foo',
          params: const [],
          throws: true,
          async: true,
        ),
        'fooWithCompletionHandler:',
      );
    });

    test('labeled, unlabeled, and preposition first parameters', () {
      expect(
        computeObjCMethodSelector(
          baseName: 'init',
          params: [_p('x')],
          throws: false,
          async: false,
        ),
        'initWithX:',
      );
      expect(
        computeObjCMethodSelector(
          baseName: 'init',
          params: [_p('_'), _p('b')],
          throws: true,
          async: false,
        ),
        'init:b:error:',
      );
      expect(
        computeObjCMethodSelector(
          baseName: 'init',
          params: [_p('withValue')],
          throws: false,
          async: false,
        ),
        'initWithValue:',
      );
      expect(
        computeObjCMethodSelector(
          baseName: 'init',
          params: [_p('from')],
          throws: false,
          async: false,
        ),
        'initFrom:',
      );
      expect(
        computeObjCMethodSelector(
          baseName: 'foo',
          params: [_p('a'), _p('_')],
          throws: false,
          async: true,
        ),
        'fooWithA::completionHandler:',
      );
    });

    test('Swift PartsOfSpeech.def prepositions vs non-prepositions', () {
      // Words that Swift does NOT treat as prepositions -> inserts With.
      for (final (label, expected) in [
        ('without', 'initWithWithout:'),
        ('withoutX', 'initWithWithoutX:'),
        ('over', 'initWithOver:'),
        ('overX', 'initWithOverX:'),
        ('like', 'initWithLike:'),
        ('about', 'initWithAbout:'),
        ('across', 'initWithAcross:'),
        ('during', 'initWithDuring:'),
        ('under', 'initWithUnder:'),
        ('through', 'initWithThrough:'),
        ('from1', 'initWithFrom1:'),
        ('_bar', 'initWith_bar:'),
      ]) {
        expect(
          computeObjCMethodSelector(
            baseName: 'init',
            params: [_p(label)],
            throws: false,
            async: false,
          ),
          expected,
          reason: 'label=$label',
        );
      }

      // Words in Swift PartsOfSpeech.def PREPOSITION -> omits With.
      for (final (label, expected) in [
        ('using', 'initUsing:'),
        ('usingKey', 'initUsingKey:'),
        ('given', 'initGiven:'),
        ('matching', 'initMatching:'),
        ('including', 'initIncluding:'),
        ('following', 'initFollowing:'),
        ('preceding', 'initPreceding:'),
        ('passing', 'initPassing:'),
        ('when', 'initWhen:'),
        ('alongside', 'initAlongside:'),
        ('from', 'initFrom:'),
        ('with', 'initWith:'),
        ('with_x', 'initWith_x:'),
        ('by', 'initBy:'),
        ('at', 'initAt:'),
        ('FROMBar', 'initFROMBar:'),
      ]) {
        expect(
          computeObjCMethodSelector(
            baseName: 'init',
            params: [_p(label)],
            throws: false,
            async: false,
          ),
          expected,
          reason: 'label=$label',
        );
      }
    });

    test('base name ending in preposition', () {
      expect(
        computeObjCMethodSelector(
          baseName: 'fooFrom',
          params: [_p('bar')],
          throws: false,
          async: false,
        ),
        'fooFromBar:',
      );
      expect(
        computeObjCMethodSelector(
          baseName: 'fooWith',
          params: [_p('bar')],
          throws: false,
          async: false,
        ),
        'fooWithBar:',
      );
      expect(
        computeObjCMethodSelector(
          baseName: 'fooUsing',
          params: [_p('bar')],
          throws: false,
          async: false,
        ),
        'fooUsingBar:',
      );
      expect(
        computeObjCMethodSelector(
          baseName: 'fooWithout',
          params: [_p('bar')],
          throws: false,
          async: false,
        ),
        'fooWithoutWithBar:',
      );
      // Zero-parameter async always appends WithCompletionHandler:.
      expect(
        computeObjCMethodSelector(
          baseName: 'fooFrom',
          params: const [],
          throws: false,
          async: true,
        ),
        'fooFromWithCompletionHandler:',
      );
    });
  });
}
