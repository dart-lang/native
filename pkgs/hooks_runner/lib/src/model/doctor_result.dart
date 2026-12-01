// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'package:hooks/hooks.dart';
import 'package:meta/meta.dart';

/// The doctor validation results produced by a single package's
/// `hook/doctor.dart`.
@experimental
final class PackageDoctorResult {
  /// The name of the package whose `hook/doctor.dart` was run.
  final String packageName;

  /// The validation results produced by this package's doctor hook.
  final List<DoctorValidationResult> validations;

  /// The wall-clock duration of running this package's doctor hook (including
  /// compilation, if needed).
  final Duration duration;

  /// Creates a [PackageDoctorResult].
  PackageDoctorResult({
    required this.packageName,
    required this.validations,
    required this.duration,
  });
}

/// The result of executing the doctor hooks from packages in the dependency
/// graph.
@experimental
final class DoctorResult {
  /// The doctor results produced by each package.
  final List<PackageDoctorResult> packageResults;

  /// All validation results produced by the doctor hooks.
  List<DoctorValidationResult> get validations => [
    for (final result in packageResults) ...result.validations,
  ];

  /// Creates a [DoctorResult].
  DoctorResult({List<PackageDoctorResult>? packageResults})
    : packageResults = packageResults ?? const [];
}
