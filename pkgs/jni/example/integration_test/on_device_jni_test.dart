// Copyright (c) 2022, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import '../../test/boxed_test.dart' as boxed_test;
import '../../test/converter_test.dart' as converter_test;
import '../../test/debug_release_test.dart' as debug_release_test;
import '../../test/exception_test.dart' as exception_test;
import '../../test/global_env_test.dart' as global_env_test;
import '../../test/isolate_test.dart' as isolate_test;
import '../../test/jarray_test.dart' as jarray_test;
import '../../test/jbyte_buffer_test.dart' as jbyte_buffer_test;
import '../../test/jiterator_test.dart' as jiterator_test;
import '../../test/jlist_test.dart' as jlist_test;
import '../../test/jmap_test.dart' as jmap_test;
import '../../test/jobject_test.dart' as jobject_test;
import '../../test/jset_test.dart' as jset_test;
import '../../test/jstring_test.dart' as jstring_test;
import '../../test/legacy_bindings_version_test.dart'
    as legacy_bindings_version_test;
import '../../test/load_test.dart' as load_test;
import '../../test/no_such_method_test.dart' as no_such_method_test;
import '../../test/on_device_jni_test_list_test.dart'
    as on_device_jni_test_list_test;
import '../../test/version_check_test.dart' as version_check_test;

void integrationTestRunner(
    String description, FutureOr<void> Function() testCallback,
    {Object? skip}) {
  testWidgets(description, (_) async {
    await testCallback();
  }, skip: skip != null && skip != false);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final testSuites = [
    boxed_test.run,
    converter_test.run,
    debug_release_test.run,
    exception_test.run,
    global_env_test.run,
    isolate_test.run,
    jarray_test.run,
    jbyte_buffer_test.run,
    jiterator_test.run,
    jlist_test.run,
    jmap_test.run,
    jobject_test.run,
    jset_test.run,
    jstring_test.run,
    legacy_bindings_version_test.run,
    load_test.run,
    no_such_method_test.run,
    on_device_jni_test_list_test.run,
    version_check_test.run,
  ];
  for (var testSuite in testSuites) {
    testSuite(testRunner: integrationTestRunner);
  }
}
