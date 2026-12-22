// Copyright (c) 2022, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';
import 'dart:isolate';

import 'package:package_config/package_config.dart';

Future<Package?> findPackage(String packageName, {Directory? directory}) async {
  final packageConfig = await findPackageConfig(directory ?? Directory.current);
  if (packageConfig != null && packageConfig[packageName] != null) {
    return packageConfig[packageName];
  }
  final isolatePackageConfigUri = await Isolate.packageConfig;
  if (isolatePackageConfigUri != null) {
    final isolatePackageConfig =
        await loadPackageConfigUri(isolatePackageConfigUri);
    return isolatePackageConfig[packageName];
  }
  return null;
}

Future<Uri?> findPackageRoot(String packageName, {Directory? directory}) async {
  return (await findPackage(packageName, directory: directory))?.root;
}

Future<bool> isPackageModifiedAfter(String packageName, DateTime time,
    [String? subDir]) async {
  final root = await findPackageRoot(packageName);
  if (root == null) {
    throw UnsupportedError('package $packageName does not exist');
  }
  var checkRoot = root;
  if (subDir != null) {
    checkRoot = root.resolve(subDir);
  }
  final dir = Directory.fromUri(checkRoot);
  if (!await dir.exists()) {
    throw UnsupportedError('can not resolve $subDir in $packageName');
  }

  // A directory's modification time is not helpful because one of
  // internal files may be modified later.
  // In case of git / pub package we might be able to check pubspec, but no
  // such technique applies for path packages.
  await for (final entry in dir.list(recursive: true)) {
    if (isAllowedSourceFile(entry)) {
      final stat = await entry.stat();
      if (stat.modified.isAfter(time)) {
        return true;
      }
    }
  }
  return false;
}

bool isAllowedSourceFile(FileSystemEntity entry) {
  return entry.path.endsWith('.dart') ||
      entry.path.endsWith('.java') ||
      entry.path.endsWith('.kt') ||
      entry.path.endsWith('.gradle.kts');
}
