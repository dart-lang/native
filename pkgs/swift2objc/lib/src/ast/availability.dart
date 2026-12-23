// Copyright (c) 2025, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

/// A Swift declaration's availability info.
abstract interface class Availability {
  abstract final List<AvailabilityInfo> availability;
}

extension AvailabilityExtension on Availability {
  bool get isUnconditionallyUnavailable =>
      availability.any((a) => a.isUnconditionallyUnavailable);
}

/// The availability for a single domain.
class AvailabilityInfo {
  String domain;
  bool unavailable;
  AvailabilityVersion? introduced;
  AvailabilityVersion? deprecated;
  AvailabilityVersion? obsoleted;

  AvailabilityInfo({
    required this.domain,
    required this.unavailable,
    required this.introduced,
    required this.deprecated,
    required this.obsoleted,
  });

  bool get isUnconditionallyUnavailable => domain == '*' && unavailable;

  bool get isEmpty =>
      domain == '*' &&
      !unavailable &&
      introduced == null &&
      deprecated == null &&
      obsoleted == null;
}

/// A version for availability.
class AvailabilityVersion implements Comparable<AvailabilityVersion> {
  int major;
  int? minor;
  int? patch;

  AvailabilityVersion({
    required this.major,
    required this.minor,
    required this.patch,
  });

  @override
  int compareTo(AvailabilityVersion other) {
    final majorDiff = major.compareTo(other.major);
    if (majorDiff != 0) return majorDiff;
    final minorDiff = (minor ?? 0).compareTo(other.minor ?? 0);
    if (minorDiff != 0) return minorDiff;
    return (patch ?? 0).compareTo(other.patch ?? 0);
  }

  @override
  String toString() => [major, minor, patch].nonNulls.join('.');
}
