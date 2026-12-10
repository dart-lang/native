// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

@Timeout(Duration(minutes: 2))
library;

import 'dart:ffi';
import 'dart:io';

import 'package:path/path.dart' as path;
import 'package:swiftgen/swiftgen.dart';
import 'package:test/test.dart';

import 'util.dart';
import 'visitors_bindings.dart';

void main() {
  group('Visitors, renaming, extensions, and dumpApi', () {
    late TestGenerator gen;

    setUpAll(() async {
      gen = TestGenerator('visitors');
      await gen.generateAndVerifyBindings();
      DynamicLibrary.open(gen.dylibFile);
    });

    test('member filtering and renamed class/property/init/method/param', () {
      final counter = Counter.alloc().createWithInitial(10);
      expect(counter.count, 10);
      counter.count = 15;
      expect(counter.count, 15);
      expect(counter.incrementBy(7), 22);
      expect(counter.count, 22);

      // Excluded members and generic type are absent from generated bindings.
      final generated = File(gen.actualOutputFile).readAsStringSync();
      expect(generated, isNot(contains('secret')));
      expect(generated, isNot(contains('genericUnsupported')));
      expect(generated, isNot(contains('GenericBox')));
    });

    test('struct and enum renamed to originalName (dropping Wrapper)', () {
      final point = Point.alloc().initWithX(3, y: 4);
      expect(point.x, 3);
      expect(point.y, 4);
      expect(point.sum(), 7);
      point.x = 10;
      expect(point.sum(), 14);

      final okStatus = Status.getSuccess();
      expect(okStatus.codeValue(), 0);
      final codeStatus = Status.withCode(404);
      expect(codeStatus.codeValue(), 404);

      final generated = File(gen.actualOutputFile).readAsStringSync();
      expect(generated, isNot(contains('hidden')));
    });

    test('globals renamed back to originalName (self-recursion guard)', () {
      expect(GlobalsWrapper.doubleIt(21), 42);
      expect(GlobalsWrapper.getGlobalCounter(), 10);
      GlobalsWrapper.setGlobalCounter(99);
      expect(GlobalsWrapper.getGlobalCounter(), 99);
      GlobalsWrapper.setGlobalCounter(10);
    });

    test(
      'extension filtering on stubbed and includeExtensions=false types',
      () {
        final counter = Counter.alloc().createWithInitial(5);
        final stubbed = counter.makeTarget();
        expect(stubbed.extraValue(), 82);

        final noExt = NoExtTarget();
        expect(noExt.directValue(), 12);

        final generated = File(gen.actualOutputFile).readAsStringSync();
        expect(
          generated,
          contains('extension StubbedTargetExtra on StubbedTarget'),
        );
        expect(generated, isNot(contains('hiddenMethod')));
        expect(generated, isNot(contains('omittedExtMethod')));
      },
    );

    test('SwiftGenerator.dumpApi() for SwiftFileInput', () async {
      final dump = await SwiftGenerator(
        target: await hostTarget,
        inputs: [
          SwiftFileInput(
            files: [Uri.file(gen.inputFile)],
            tempModuleName: 'visitors_dump_api',
          ),
        ],
        output: Output(
          module: 'visitors_dump_api',
          dartFile: Uri.file(path.join(gen.tempDir, 'unused.dart')),
          objectiveCFile: Uri.file(path.join(gen.tempDir, 'unused.m')),
        ),
      ).dumpApi();

      expect(dump, contains('SwiftClass(FilteredCounter,'));
      expect(dump, contains('Property(value, SwiftClass(FilteredCounter,'));
      expect(dump, contains('Method(add:delta, SwiftClass(FilteredCounter,'));
      expect(dump, contains('Struct(Point,'));
      expect(dump, contains('EnumClass(Status,'));
      expect(dump, contains('EnumCase(ok, EnumClass(Status,'));
      expect(dump, contains('Extension(StubbedTarget,'));
      expect(dump, contains('Func(doubleIt,'));
      expect(dump, contains('Global(globalCounter,'));
    });

    test('SwiftGenerator.dumpApi() for ObjCCompatibleSwiftFileInput', () async {
      final callbacksFile = path.join(gen.testDir, 'callbacks.swift');
      final dump = await SwiftGenerator(
        target: await hostTarget,
        inputs: [
          ObjCCompatibleSwiftFileInput(files: [Uri.file(callbacksFile)]),
        ],
        output: Output(
          module: 'callbacks_dump_api',
          dartFile: Uri.file(path.join(gen.tempDir, 'unused_cb.dart')),
          objectiveCFile: Uri.file(path.join(gen.tempDir, 'unused_cb.m')),
        ),
      ).dumpApi();

      expect(dump, contains('ObjCInterface(TestMessageService,'));
    });
  });
}
