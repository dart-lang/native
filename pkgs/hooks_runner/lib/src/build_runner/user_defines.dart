// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:developer';

import 'package:file/file.dart';
import 'package:hooks/hooks.dart';
import 'package:logging/logging.dart';
import 'package:yaml/yaml.dart';

import 'build_runner.dart';
import 'doctor_hook_runner.dart';
import 'failure.dart';
import 'hook_io.dart';
import 'result.dart';

/// The user-defines information passed from the SDK to
/// [NativeAssetsBuildRunner] and [DoctorHookRunner].
///
/// Currently only holds [workspacePubspec]. (In the future this class will also
/// take command-line arguments and a working directory for the command-line
/// argument paths to be resolved against.)
class UserDefines {
  /// The pubspec.yaml of the pub workspace.
  ///
  /// User-defines are read from this file.
  final Uri? workspacePubspec;

  UserDefines({required this.workspacePubspec});
}

class LoadedUserDefines {
  final List<String> pubspecErrors;

  final Map<String, Map<String, Object?>> pubspecDefines;

  final Uri pubspecBasePath;

  LoadedUserDefines({
    required this.pubspecErrors,
    required this.pubspecDefines,
    required this.pubspecBasePath,
  });

  PackageUserDefines operator [](String packageName) => PackageUserDefines(
    workspacePubspec: switch (pubspecDefines[packageName]) {
      null => null,
      final defines => PackageUserDefinesSource(
        defines: defines,
        basePath: pubspecBasePath,
      ),
    },
  );
}

/// Loads and validates `hooks.user_defines` from
/// [UserDefines.workspacePubspec].
Future<LoadedUserDefines?> loadUserDefines({
  required FileSystem fileSystem,
  required UserDefines? userDefines,
  required TimelineTask task,
}) async => timeAsync(task, '_loadUserDefines', () async {
  final pubspec = userDefines?.workspacePubspec;
  if (pubspec == null) {
    return null;
  }
  final contents = await timeAsync(
    task,
    'read pubspec.yaml',
    () async => await fileSystem.file(pubspec).readAsString(),
  );
  final decoded = await timeAsync(
    task,
    'parse pubspec.yaml',
    () async => loadYaml(contents) as Map<Object?, Object?>,
  );
  final errors = _validateHooksUserDefinesFromPubspec(decoded);
  final defines = _readHooksUserDefinesFromPubspec(decoded);
  return LoadedUserDefines(
    pubspecErrors: errors,
    pubspecDefines: defines,
    pubspecBasePath: pubspec,
  );
});

/// Logs any pubspec errors in [loadedUserDefines] and returns
/// [HooksRunnerFailure.projectConfig] when invalid.
Result<void, HooksRunnerFailure> checkUserDefines(
  LoadedUserDefines? loadedUserDefines, {
  required Logger logger,
}) {
  if (loadedUserDefines?.pubspecErrors.isNotEmpty ?? false) {
    logger.severe('pubspec.yaml contains errors');
    for (final error in loadedUserDefines!.pubspecErrors) {
      logger.severe(error);
    }
    return const Failure(HooksRunnerFailure.projectConfig);
  }
  return const Success(null);
}

/// Returns a list of errors for [_readHooksUserDefinesFromPubspec].
List<String> _validateHooksUserDefinesFromPubspec(
  Map<Object?, Object?> pubspec,
) {
  final hooks = pubspec['hooks'];
  if (hooks == null) return [];
  if (hooks is! Map) {
    return ["Expected 'hooks' to be a map. Found: '$hooks'"];
  }
  final userDefines = hooks['user_defines'];
  if (userDefines == null) return [];
  if (userDefines is! Map) {
    return [
      "Expected 'hooks.user_defines' to be a map. Found: '$userDefines'",
    ];
  }

  final errors = <String>[];
  for (final MapEntry(:key, :value) in userDefines.entries) {
    if (key is! String) {
      errors.add(
        "Expected 'hooks.user_defines' to be a map with string keys."
        " Found key: '$key'.",
      );
    }
    if (value is! Map) {
      errors.add(
        "Expected 'hooks.user_defines.$key' to be a map. Found: '$value'",
      );
      continue;
    }
    for (final childKey in value.keys) {
      if (childKey is! String) {
        errors.add(
          "Expected 'hooks.user_defines.$key' to be a "
          "map with string keys. Found key: '$childKey'.",
        );
      }
    }
  }
  return errors;
}

/// Reads the user-defines from a pubspec.yaml in the suggested location.
///
/// SDKs do not have to follow this, they might support user-defines in a
/// different way.
///
/// The [pubspec] is expected to be the decoded yaml, a Map.
///
/// Before invoking, check errors with [_validateHooksUserDefinesFromPubspec].
Map<String, Map<String, Object?>> _readHooksUserDefinesFromPubspec(
  Map<Object?, Object?> pubspec,
) {
  assert(_validateHooksUserDefinesFromPubspec(pubspec).isEmpty);
  final hooks = pubspec['hooks'];
  if (hooks is! Map) {
    return {};
  }
  final userDefines = hooks['user_defines'];
  if (userDefines is! Map) {
    return {};
  }
  return {
    for (final MapEntry(:key, :value) in userDefines.entries)
      if (key is String)
        key: {
          if (value is Map)
            for (final MapEntry(:key, :value) in value.entries)
              if (key is String) key: value,
        },
  };
}
