// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'package:logging/logging.dart';
import 'package:swift2objc/src/ast/ast.dart';
import 'package:swift2objc/src/context.dart';
import 'package:swift2objc/src/generator/generator.dart';
import 'package:swift2objc/src/transformer/transformer.dart';
import 'package:test/test.dart';

import 'ast_test_utils.dart';

void main() {
  final context = Context(Logger.root);

  MethodDeclaration makeMethodWithLine(
    int line,
    String name,
    ReferredType returnType, {
    List<Parameter> params = const [],
    bool isStatic = false,
    bool throws = false,
    bool async = false,
    bool isOperator = false,
  }) => MethodDeclaration(
    id: 'm:$line',
    name: name,
    source: null,
    lineNumber: line,
    availability: const [],
    returnType: returnType,
    params: params,
    isStatic: isStatic,
    throws: throws,
    async: async,
    isOperator: isOperator,
  );

  test('resolves Self return and parameter types on classes', () {
    final cls = makeClass(
      'Queue',
      isIncluded: true,
      methods: [
        makeMethodWithLine(1, 'defaultQueue', selfType, isStatic: true),
        makeMethodWithLine(2, 'copy', selfType),
        makeMethodWithLine(
          3,
          'merge',
          selfType,
          params: [
            Parameter(name: 'with', internalName: 'other', type: selfType),
          ],
        ),
        makeMethodWithLine(
          4,
          'normal',
          stringType,
          params: [Parameter(name: 'value', type: intType)],
        ),
        makeMethodWithLine(
          5,
          '+',
          selfType,
          isStatic: true,
          isOperator: true,
          params: [
            Parameter(name: 'lhs', type: selfType),
            Parameter(name: 'rhs', type: selfType),
          ],
        ),
        makeMethodWithLine(6, 'fetch', selfType, async: true, throws: true),
        makeMethodWithLine(
          7,
          'optionalCopy',
          OptionalType(selfType),
          params: [Parameter(name: 'other', type: OptionalType(selfType))],
        ),
        makeMethodWithLine(
          8,
          'update',
          voidType,
          params: [
            Parameter(
              name: '_',
              internalName: 'value',
              type: InoutType(selfType),
            ),
          ],
        ),
      ],
    );

    final result =
        transform(context, [cls], filter: (_) => true).single
            as ClassDeclaration;
    final output = generate([result]);

    expect(
      output,
      contains('''
  @objc static public func defaultQueue() -> QueueWrapper {
    let result = Queue.defaultQueue()
    return QueueWrapper(result)
  }
'''),
    );
    expect(
      output,
      contains('''
  @objc public func copy() -> QueueWrapper {
    let result = wrappedInstance.copy()
    return QueueWrapper(result)
  }
'''),
    );
    expect(
      output,
      contains('''
  @objc public func merge(with other: QueueWrapper) -> QueueWrapper {
    let result = wrappedInstance.merge(with: other.wrappedInstance)
    return QueueWrapper(result)
  }
'''),
    );
    expect(
      output,
      contains('''
  @objc public func normal(value: Int) -> String {
    return wrappedInstance.normal(value: value)
  }
'''),
    );
    expect(
      output,
      contains('''
  @objc public func fetch() async throws -> QueueWrapper {
    let result = try await wrappedInstance.fetch()
    return QueueWrapper(result)
  }
'''),
    );
    expect(
      output,
      contains('''
  @objc public func optionalCopy(other: QueueWrapper?) -> QueueWrapper? {
    let result = wrappedInstance.optionalCopy(other: other?.wrappedInstance)
    return result == nil ? nil : QueueWrapper(result!)
  }
'''),
    );
    expect(
      output,
      contains('''
  @objc public func update(_ value: QueueWrapper) {
    return wrappedInstance.update(&value.wrappedInstance)
  }
'''),
    );
    expect(output, isNot(contains('Self')));
    expect(output, isNot(contains('func add')));
  });

  test('keeps non-Self operators transformed', () {
    final cls = makeClass('Number', isIncluded: true);
    cls.methods = [
      makeMethodWithLine(
        1,
        '+',
        intType,
        isStatic: true,
        isOperator: true,
        params: [
          Parameter(name: 'lhs', type: cls.asDeclaredType),
          Parameter(name: 'rhs', type: cls.asDeclaredType),
        ],
      ),
    ];

    final result =
        transform(context, [cls], filter: (_) => true).single
            as ClassDeclaration;
    final output = generate([result]);

    expect(
      output,
      contains('''
  @objc static public func add(lhs: NumberWrapper, rhs: NumberWrapper) -> Int {
    return lhs.wrappedInstance + rhs.wrappedInstance
  }
'''),
    );
  });

  test('resolves Self types on structs', () {
    final struct = makeStruct(
      'Box',
      isIncluded: true,
      methods: [
        makeMethodWithLine(
          1,
          'replacing',
          selfType,
          params: [
            Parameter(name: 'with', internalName: 'other', type: selfType),
          ],
        ),
      ],
    );

    final result =
        transform(context, [struct], filter: (_) => true).single
            as ClassDeclaration;
    final output = generate([result]);

    expect(
      output,
      contains('''
  @objc public func replacing(with other: BoxWrapper) -> BoxWrapper {
    let result = wrappedInstance.replacing(with: other.wrappedInstance)
    return BoxWrapper(result)
  }
'''),
    );
    expect(output, isNot(contains('Self')));
  });

  test('resolves Self property types', () {
    final cls = makeClass(
      'Node',
      isIncluded: true,
      properties: [
        makeProp(
          'p:prototype',
          'prototype',
          selfType,
          hasSetter: false,
          hasExplicitGetter: true,
        ),
        makeProp(
          'p:next',
          'next',
          OptionalType(selfType),
          hasSetter: true,
          hasExplicitGetter: true,
        ),
      ],
    );

    final result =
        transform(context, [cls], filter: (_) => true).single
            as ClassDeclaration;
    final output = generate([result]);

    expect(
      output,
      contains('''
  @objc public var prototype: NodeWrapper {
    get {
      NodeWrapper(wrappedInstance.prototype)
    }
  }
'''),
    );
    expect(
      output,
      contains('''
  @objc public var next: NodeWrapper? {
    get {
      wrappedInstance.next == nil ? nil : NodeWrapper(wrappedInstance.next!)
    }
    set {
      wrappedInstance.next = newValue?.wrappedInstance
    }
  }
'''),
    );
  });

  test('resolves Self types in extensions and initializers', () {
    final cls = makeClass('Queue', isIncluded: true);
    final extension = makeExtension(
      cls,
      methods: [
        makeMethodWithLine(
          1,
          'chain',
          selfType,
          params: [
            Parameter(name: 'with', internalName: 'other', type: selfType),
          ],
        ),
      ],
      initializers: [
        InitializerDeclaration(
          id: 'i:1',
          source: null,
          availability: const [],
          params: [Parameter(name: 'other', type: selfType)],
          hasObjCAnnotation: true,
          isOverriding: false,
          throws: false,
          async: false,
          isFailable: true,
        ),
      ],
    );

    final result = transform(context, [cls, extension]);
    final output = generate(result);

    expect(
      output,
      contains('''
@objc extension QueueWrapper {
  @objc public func chain(with other: QueueWrapper) -> QueueWrapper {
    let result = wrappedInstance.chain(with: other.wrappedInstance)
    return QueueWrapper(result)
  }

  @objc public convenience init?(other: QueueWrapper) {
    if let instance = Queue(other: other.wrappedInstance) {
      self.init(instance)
    } else {
      return nil
    }
  }

}
'''),
    );
    expect(output, isNot(contains('Self')));
  });
}
