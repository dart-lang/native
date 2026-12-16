// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';

import 'package:jnigen/src/bindings/dart_generator.dart';
import 'package:jnigen/src/bindings/excluder.dart';
import 'package:jnigen/src/bindings/linker.dart';
import 'package:jnigen/src/bindings/renamer.dart';
import 'package:jnigen/src/config/config_types.dart';
import 'package:jnigen/src/elements/elements.dart';
import 'package:test/test.dart';

void main() {
  test(
    'generates declaring className, jClass overrides, and transitive '
    'superInterfaces',
    () async {
      final voidType = PrimitiveType.fromJson(const {'name': 'void'});
      final intType = PrimitiveType.fromJson(const {'name': 'int'});

      final rootIface = ClassDecl(
        declKind: DeclKind.interfaceKind,
        binaryName: 'com.example.RootIface',
        modifiers: {'public', 'interface', 'abstract'},
        methods: [
          Method(
            name: 'rootMethod',
            returnType: voidType.clone(),
            modifiers: {'public', 'abstract'},
          ),
        ],
      );
      final midIface = ClassDecl(
        declKind: DeclKind.interfaceKind,
        binaryName: 'com.example.MidIface',
        modifiers: {'public', 'interface', 'abstract'},
        interfaces: [DeclaredType(binaryName: 'com.example.RootIface')],
      );
      final leafIface = ClassDecl(
        declKind: DeclKind.interfaceKind,
        binaryName: 'com.example.LeafIface',
        modifiers: {'public', 'interface', 'abstract'},
        interfaces: [DeclaredType(binaryName: 'com.example.MidIface')],
      );
      final widgetClass = ClassDecl(
        declKind: DeclKind.classKind,
        binaryName: 'com.example.Widget',
        modifiers: {'public'},
        interfaces: [DeclaredType(binaryName: 'com.example.LeafIface')],
        fields: [
          Field(
            name: 'count',
            modifiers: {'public'},
            type: intType.clone(),
          ),
        ],
        methods: [
          Method(
            name: '<init>',
            returnType: voidType.clone(),
            modifiers: {'public'},
          ),
          Method(
            name: 'draw',
            returnType: voidType.clone(),
            modifiers: {'public'},
          ),
        ],
      );

      final tempDir = await Directory.fromUri(
        Directory.current.uri.resolve('.dart_tool/'),
      ).createTemp('jnigen_proguard_');
      addTearDown(() => tempDir.deleteSync(recursive: true));
      final outputFile = File.fromUri(tempDir.uri.resolve('bindings.dart'));

      final classes = Classes({
        for (final decl in [rootIface, midIface, leafIface, widgetClass])
          decl.binaryName: decl,
      });
      final config = JniGenerator(
        input: Input(classes: classes.decls.keys.toList()),
        output: Output(
          dart: DartOutput(
            path: outputFile.uri,
            structure: OutputStructure.singleFile,
          ),
        ),
      );
      classes.accept(Excluder(config));
      await classes.accept(Linker(config));
      classes.accept(Renamer(config));
      await classes.accept(DartGenerator(config));

      final generated = outputFile.readAsStringSync();

      // Version check reflects package:jni 2.0.
      expect(generated, contains(r'jni$_.JniVersionCheck(2, 0)'));

      // Class lookup via JClass.forName.
      expect(
        generated,
        contains(r"jni$_.JClass.forName(r'com/example/Widget')"),
      );
      // $Type$.jClass override.
      expect(
        generated,
        matches(
          RegExp(
            r'jni\$_\.JClass get jClass =>\s*'
            r"jni\$_\.JClass\.forName\(r'com/example/Widget'\);",
          ),
        ),
      );
      // Own constructor, method, and field use Widget as declaring class.
      expect(
        generated,
        matches(
          RegExp(
            r'static final _id_new\$ = _class\.constructorId\(\s*'
            r"r'com/example/Widget',\s*r'\(\)V',?\s*\);",
          ),
        ),
      );
      expect(
        generated,
        matches(
          RegExp(
            r'static final _id_draw = Widget\._class\.instanceMethodId\(\s*'
            r"r'com/example/Widget',\s*r'draw',\s*r'\(\)V',?\s*\);",
          ),
        ),
      );
      expect(
        generated,
        matches(
          RegExp(
            r'static final _id_count = Widget\._class\.instanceFieldId\(\s*'
            r"r'com/example/Widget',\s*r'count',\s*r'I',?\s*\);",
          ),
        ),
      );
      // Cloned inherited interface method records original declaring interface.
      expect(
        generated,
        matches(
          RegExp(
            r'static final _id_rootMethod = '
            r'Widget\._class\.instanceMethodId\(\s*'
            r"r'com/example/RootIface',\s*r'rootMethod',\s*r'\(\)V',?\s*\);",
          ),
        ),
      );
      // LeafIface implementer.add emits sorted transitive superInterfaces.
      expect(
        generated,
        matches(
          RegExp(
            r'superInterfaces: const \[\s*'
            r"r'com\.example\.MidIface',\s*"
            r"r'com\.example\.RootIface',?\s*\],",
          ),
        ),
      );
      // RootIface passes required empty superInterfaces: const [].
      expect(
        generated,
        matches(
          RegExp(
            r"implementer\.add\(\s*r'com\.example\.RootIface',\s*\$p,\s*"
            r'_\$invokePointer,\s*\[[^\]]*\],\s*'
            r'superInterfaces: const \[\],?\s*\);',
          ),
        ),
      );

      // Verify the generated bindings pass `dart analyze` with zero issues.
      final analyzeResult = await Process.run(
        Platform.resolvedExecutable,
        ['analyze', outputFile.path],
      );
      expect(
        analyzeResult.exitCode,
        0,
        reason: '${analyzeResult.stdout}\n${analyzeResult.stderr}',
      );
    },
  );
}
