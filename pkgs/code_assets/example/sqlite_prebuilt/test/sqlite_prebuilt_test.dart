// Copyright (c) 2025, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

// ignore_for_file: experimental_member_use

import 'package:code_assets/code_assets.dart';
import 'package:hooks/hooks.dart';
import 'package:sqlite_prebuilt/sqlite_prebuilt.dart';
import 'package:test/test.dart';

import '../hook/doctor.dart' as doctor_hook;

void main() {
  test('version', () {
    expect(version, isNotEmpty);
    expect(version, startsWith('3.'));
  });

  test('doctor hook', () async {
    await testDoctorHook(
      mainMethod: doctor_hook.main,
      extensions: [
        DoctorCodeAssetExtension(
          configs: [
            DoctorCodeConfig(
              targetOS: OS.current,
              targetArchitecture: Architecture.current,
            ),
          ],
        ),
      ],
      check: (input, output) {
        expect(output.validations, hasLength(1));
        expect(output.validations.single.title, 'SQLite3');
      },
    );
  });

  test('doctor hook reports cross-compilation warning', () async {
    final otherOS = OS.current == OS.linux ? OS.windows : OS.linux;
    await testDoctorHook(
      mainMethod: doctor_hook.main,
      extensions: [
        DoctorCodeAssetExtension(
          configs: [
            DoctorCodeConfig(
              targetOS: otherOS,
              targetArchitecture: Architecture.x64,
            ),
            DoctorCodeConfig(
              targetOS: otherOS,
              targetArchitecture: Architecture.arm64,
            ),
          ],
        ),
      ],
      check: (input, output) {
        expect(output.validations, hasLength(1));
        final validation = output.validations.single;
        expect(validation.type, DoctorValidationType.partial);
        expect(validation.statusInfo, 'cross-compilation not supported');
        expect(
          validation.messages.single.message,
          allOf(
            contains('${OS.current} ${Architecture.current}'),
            contains('$otherOS arm64, $otherOS x64'),
          ),
        );
      },
    );
  });

  test('doctor hook without code assets extension', () async {
    await testDoctorHook(
      mainMethod: doctor_hook.main,
      check: (input, output) {
        expect(output.validations, hasLength(1));
        expect(
          output.validations.single.type,
          DoctorValidationType.notAvailable,
        );
      },
    );
  });
}
