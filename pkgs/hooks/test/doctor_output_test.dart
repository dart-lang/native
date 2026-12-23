// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:convert';

import 'package:hooks/hooks.dart';
import 'package:test/test.dart';

void main() {
  test('DoctorOutputBuilder->JSON->DoctorOutput', () async {
    final builder = DoctorOutputBuilder();
    builder.addValidation(
      DoctorValidationResult(
        title: 'C toolchain',
        type: .success,
        statusInfo: 'Clang 16.0.0',
        messages: [
          DoctorValidationMessage('Clang found at /usr/bin/clang'),
          DoctorValidationMessage.hint('Consider upgrading to Clang 17'),
        ],
      ),
    );
    builder.addValidations([
      DoctorValidationResult(
        title: 'CMake',
        type: .missing,
        messages: [DoctorValidationMessage.error('CMake not found on PATH')],
      ),
      DoctorValidationResult(title: 'Visual Studio', type: .notAvailable),
    ]);

    final output = builder.build();
    expect(json.decode(output.toString()), output.json);

    expect(output.validations, hasLength(3));

    final first = output.validations[0];
    expect(first.title, 'C toolchain');
    expect(first.type, DoctorValidationType.success);
    expect(first.statusInfo, 'Clang 16.0.0');
    expect(first.json['title'], 'C toolchain');
    expect(first.toString(), contains('C toolchain'));
    expect(first.messages, hasLength(2));
    expect(first.messages[0].type, DoctorValidationMessageType.information);
    expect(first.messages[0].type.toString(), 'information');
    expect(first.messages[0].message, 'Clang found at /usr/bin/clang');
    expect(first.messages[0].json['message'], 'Clang found at /usr/bin/clang');
    expect(first.messages[0].toString(), 'Clang found at /usr/bin/clang');
    expect(first.messages[1].type, DoctorValidationMessageType.hint);
    expect(first.messages[1].message, 'Consider upgrading to Clang 17');

    final second = output.validations[1];
    expect(second.title, 'CMake');
    expect(second.type, DoctorValidationType.missing);
    expect(second.statusInfo, isNull);
    expect(second.messages.single.type, DoctorValidationMessageType.error);
    expect(second.messages.single.message, 'CMake not found on PATH');

    final third = output.validations[2];
    expect(third.title, 'Visual Studio');
    expect(third.type, DoctorValidationType.notAvailable);
    expect(third.type.toString(), 'not_available');
    expect(third.messages, isEmpty);
    expect(
      third,
      DoctorValidationResult(title: 'Visual Studio', type: .notAvailable),
    );
    expect(
      third.hashCode,
      DoctorValidationResult(
        title: 'Visual Studio',
        type: .notAvailable,
      ).hashCode,
    );
    expect(
      second.messages.single,
      DoctorValidationMessage.error('CMake not found on PATH'),
    );
    expect(
      second.messages.single.hashCode,
      DoctorValidationMessage.error('CMake not found on PATH').hashCode,
    );

    final unknownOutput = DoctorOutput({
      'validations': [
        {
          'title': 'Future category',
          'type': 'future_validation_type',
          'messages': [
            {'message': 'Future message', 'type': 'future_message_type'},
          ],
        },
        {'title': 'Reserved crash type', 'type': 'crash'},
      ],
    });
    expect(unknownOutput.validations, hasLength(2));
    final unknownValidation = unknownOutput.validations[0];
    expect(unknownValidation.type, DoctorValidationType.partial);
    expect(
      unknownValidation.messages.single.type,
      DoctorValidationMessageType.hint,
    );
    expect(unknownOutput.validations[1].type, DoctorValidationType.partial);

    final dummyInput =
        (DoctorInputBuilder()..setupDoctor(
              packageName: 'my_package',
              packageRoot: Uri.directory('/tmp/my_package/'),
              outputFile: Uri.file('/tmp/my_package/output.json'),
            ))
            .build();
    expect(
      await ProtocolBase.validateDoctorOutput(dummyInput, unknownOutput),
      isEmpty,
    );
  });
}
