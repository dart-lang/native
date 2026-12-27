// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

// ignore_for_file: experimental_member_use

import 'package:code_assets/code_assets.dart';
import 'package:hooks/hooks.dart';
import 'package:sqlite_prebuilt/src/find_sqlite.dart';

void main(List<String> args) async {
  await doctor(args, (input, output) async {
    final code = input.config.code;
    if (code == null) {
      output.addValidation(
        DoctorValidationResult(
          title: 'SQLite3',
          type: DoctorValidationType.notAvailable,
          statusInfo: 'code assets not supported by SDK',
        ),
      );
      return;
    }
    final targets = {
      for (final config in code) (config.targetOS, config.targetArchitecture),
    };
    final crossCompileTargets = <(OS, Architecture)>[];
    for (final target in targets) {
      switch (target) {
        case (OS.windows, final arch)
            when OS.current == OS.windows &&
                arch == Architecture.current &&
                (arch == Architecture.x64 || arch == Architecture.arm64):
          output.addValidation(
            DoctorValidationResult(
              title: 'SQLite3',
              type: DoctorValidationType.success,
              messages: [
                DoctorValidationMessage(
                  'Prebuilt sqlite3.dll is downloaded automatically during '
                  'build.',
                ),
              ],
            ),
          );
        case (OS.linux, final arch)
            when OS.current == OS.linux &&
                arch == Architecture.current &&
                arch == Architecture.x64:
          final dylib = findLinuxLibsqlite3();
          if (dylib != null) {
            output.addValidation(
              DoctorValidationResult(
                title: 'SQLite3',
                type: DoctorValidationType.success,
                messages: [
                  DoctorValidationMessage(
                    'Found libsqlite3.so at ${dylib.toFilePath()}',
                  ),
                ],
              ),
            );
          } else {
            output.addValidation(
              DoctorValidationResult(
                title: 'SQLite3',
                type: DoctorValidationType.missing,
                messages: [
                  DoctorValidationMessage.error(
                    'libsqlite3.so not found in default locations.',
                  ),
                  DoctorValidationMessage.hint(
                    'Install libsqlite3 (e.g. `sudo apt install '
                    'libsqlite3-dev`).',
                  ),
                ],
              ),
            );
          }
        case (OS.macOS, final arch)
            when OS.current == OS.macOS && arch == Architecture.current:
          final brew = findBrew();
          final dylib = brew != null ? findMacOSLibsqlite3(brew: brew) : null;
          if (dylib != null) {
            output.addValidation(
              DoctorValidationResult(
                title: 'SQLite3',
                type: DoctorValidationType.success,
                messages: [
                  DoctorValidationMessage(
                    'Found brew at ${brew!.toFilePath()}',
                  ),
                  DoctorValidationMessage(
                    'Found libsqlite3.dylib at ${dylib.toFilePath()}',
                  ),
                ],
              ),
            );
          } else {
            output.addValidation(
              DoctorValidationResult(
                title: 'SQLite3',
                type: DoctorValidationType.missing,
                messages: [
                  if (brew == null) ...[
                    DoctorValidationMessage.error('brew not found on PATH.'),
                    DoctorValidationMessage.hint(
                      'Install Homebrew from https://brew.sh and run '
                      '`brew install sqlite`.',
                    ),
                  ] else ...[
                    DoctorValidationMessage(
                      'Found brew at ${brew.toFilePath()}',
                    ),
                    DoctorValidationMessage.error(
                      'sqlite not found via Homebrew.',
                    ),
                    DoctorValidationMessage.hint('Run `brew install sqlite`.'),
                  ],
                ],
              ),
            );
          }
        case (final os, final arch)
            when os != OS.current || arch != Architecture.current:
          crossCompileTargets.add((os, arch));
        case (final os, final arch):
          output.addValidation(
            DoctorValidationResult(
              title: 'SQLite3',
              type: DoctorValidationType.notAvailable,
              statusInfo: '$os $arch not supported',
              messages: [
                DoctorValidationMessage.error(
                  'Prebuilt sqlite3 is not supported on $os $arch.',
                ),
              ],
            ),
          );
      }
    }
    if (crossCompileTargets.isNotEmpty) {
      final formattedTargets = [
        for (final (os, arch) in crossCompileTargets) '$os $arch',
      ]..sort();
      output.addValidation(
        DoctorValidationResult(
          title: 'SQLite3',
          type: DoctorValidationType.partial,
          statusInfo: 'cross-compilation not supported',
          messages: [
            DoctorValidationMessage.hint(
              'Cross-compilation on ${OS.current} ${Architecture.current} '
              'to ${formattedTargets.join(', ')} is not supported with host '
              'package managers. Please use a different sqlite package for '
              'cross-compilation.',
            ),
          ],
        ),
      );
    }
  });
}
