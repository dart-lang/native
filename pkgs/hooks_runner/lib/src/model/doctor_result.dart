// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'package:hooks/hooks.dart';
import 'package:meta/meta.dart';

/// The reason a package's `hook/doctor.dart` crashed.
@experimental
enum DoctorHookCrashReason {
  /// Compiling `hook/doctor.dart` failed.
  compileFailed,

  /// The hook process exited with a non-zero exit code.
  nonZeroExit,

  /// The hook did not produce valid `DoctorOutput` JSON.
  invalidOutput,

  /// Acquiring the directory lock, compiling, or running the hook timed out.
  timeout,

  /// A file system error prevented running the hook.
  fileSystemError,
}

/// The doctor result produced by a single package's `hook/doctor.dart`.
///
/// Either a [PackageDoctorSuccess] containing the hook's validation results, or
/// a [PackageDoctorCrash] if the hook failed to compile, exited non-zero,
/// produced invalid output, timed out, or encountered a file system error.
@experimental
sealed class PackageDoctorResult {
  /// The name of the package whose `hook/doctor.dart` was run.
  final String packageName;

  /// The wall-clock duration of running this package's doctor hook (including
  /// compilation, if needed).
  final Duration duration;

  /// Shortest dependency path from a workspace root package to [packageName],
  /// preferring regular `dependencies` over `dev_dependencies`.
  ///
  /// Starts with a workspace root and ends with [packageName] (so
  /// `[packageName]` when [packageName] itself is a workspace root), or empty
  /// when `package_graph.json` does not record workspace roots.
  final List<String> dependencyPath;

  /// Whether [packageName] is reachable only via a workspace root's
  /// `dev_dependencies`.
  final bool isDevDependency;

  /// Sorted names of all workspace root packages that can reach [packageName].
  final List<String> retainingRoots;

  const PackageDoctorResult._({
    required this.packageName,
    required this.duration,
    this.dependencyPath = const [],
    this.isDevDependency = false,
    this.retainingRoots = const [],
  });
}

/// The result of a package's `hook/doctor.dart` that completed and produced
/// valid output.
///
/// The individual [validations] may still report missing or partially available
/// tooling.
@experimental
final class PackageDoctorSuccess extends PackageDoctorResult {
  /// The validation results produced by this package's doctor hook.
  final List<DoctorValidationResult> validations;

  /// Creates a [PackageDoctorSuccess].
  const PackageDoctorSuccess({
    required super.packageName,
    required this.validations,
    required super.duration,
    super.dependencyPath,
    super.isDevDependency,
    super.retainingRoots,
  }) : super._();
}

/// The result of a package's `hook/doctor.dart` that crashed instead of
/// producing valid diagnostic output.
@experimental
final class PackageDoctorCrash extends PackageDoctorResult {
  /// The category of failure that caused the doctor hook to crash.
  final DoctorHookCrashReason reason;

  /// A short summary of the crash suitable for display in a status header.
  final String statusInfo;

  /// Diagnostic messages describing the crash.
  final List<DoctorValidationMessage> messages;

  /// Creates a [PackageDoctorCrash].
  const PackageDoctorCrash({
    required super.packageName,
    required super.duration,
    required this.reason,
    required this.statusInfo,
    required this.messages,
    super.dependencyPath,
    super.isDevDependency,
    super.retainingRoots,
  }) : super._();
}

/// The result of executing the doctor hooks from packages in the dependency
/// graph.
@experimental
final class DoctorResult {
  /// The doctor results produced by each package, sorted alphabetically by
  /// [PackageDoctorResult.packageName].
  ///
  /// Within each [PackageDoctorSuccess], [PackageDoctorSuccess.validations] and
  /// each validation's [DoctorValidationResult.messages] preserve the order
  /// emitted by the hook.
  final List<PackageDoctorResult> packageResults;

  /// Creates a [DoctorResult], sorting [packageResults] alphabetically by
  /// [PackageDoctorResult.packageName].
  DoctorResult({List<PackageDoctorResult>? packageResults})
    : packageResults = packageResults == null
          ? const []
          : ([...packageResults]
              ..sort((a, b) => a.packageName.compareTo(b.packageName)));
}
