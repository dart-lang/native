// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io' show HttpClient, Platform;

import 'package:meta/meta.dart';

/// Environment variables respected by [HttpClient.findProxyFromEnvironment].
///
/// We forward them to allow hooks to make HTTP requests in environments where
/// a proxy is required.
const _httpProxyEnvironmentVariables = {
  'http_proxy',
  'https_proxy',
  'no_proxy',
  'HTTP_PROXY',
  'HTTPS_PROXY',
  'NO_PROXY',
};

/// Determines whether to allow an environment variable through if no custom
/// hook environment is passed in.
///
/// This allows environment variables needed to run mainstream compilers.
bool includeHookEnvironmentVariable(String environmentVariableName) {
  // Typically, we'd find the NDK through ANDROID_HOME alone. In some cases
  // where users have an NDK in nonstandard locations, these environment
  // variables are used as well, e.g. in
  // https://github.com/actions/runner-images/blob/main/images/ubuntu/Ubuntu2404-Readme.md#environment-variables-2
  const nonStandardNdkEnvironmentVariables = {
    'ANDROID_NDK',
    'ANDROID_NDK_HOME',
    'ANDROID_NDK_LATEST_HOME',
    'ANDROID_NDK_ROOT',
  };

  const staticVariablesFilter = {
    'ANDROID_HOME', // Needed for the NDK.
    ...nonStandardNdkEnvironmentVariables,
    'APPDATA', // Needed for NuGet.
    'DEVELOPER_DIR', // Needed for Xcode.
    'GOPATH', // Needed for installed Go apps.
    'HOME', // Needed to find tools in default install locations.
    'JAVA_HOME', // Needed for Java tools.
    'LIBCLANG_PATH', // Needed for Rust's bindgen + clang-sys.
    'LOCALAPPDATA', // Needed for dart_data_home and pub.
    'PATH', // Needed to invoke native tools.
    'PATHEXT', // Needed to resolve executable file extensions on Windows.
    'PKG_CONFIG_PATH', // Needed for pkg-config.
    'PROGRAMDATA', // Needed for vswhere.exe.
    'PROCESSOR_ARCHITECTURE', // Needed for CMake Android on Windows.
    // Note: Do not allowlist a `PUB_` prefix to avoid leaking
    // user-configured `PUB_*` token variables or forwarding volatile
    // variables like `PUB_ENVIRONMENT` that bust hook caches.
    'PUB_CACHE', // Needed for pub.
    'PUB_HOSTED_URL', // Needed for pub.
    'SDKROOT', // Needed for Xcode.
    'SYSTEMDRIVE', // Needed for CMake.
    'SYSTEMROOT', // Needed for process invocations on Windows.
    'TEMP', // Needed for temp dirs in Dart process.
    'TMP', // Needed for temp dirs in Dart process.
    'TMPDIR', // Needed for temp dirs in Dart process.
    'USERPROFILE', // Needed to find tools in default install locations.
    'WINDIR', // Needed for CMake.
    ..._httpProxyEnvironmentVariables,
  };

  const variablePrefixesFilter = {
    'CARGO_', // Needed for the Rust package manager.
    'CCACHE_', // Needed for Ccache.
    'DOTNET_', // Needed for .Net.
    'NIX_', // Needed for Nix-installed toolchains.
    'NUGET_', // Needed for NuGet.
    'RUSTUP_', // Needed for the Rust toolchain installer.
    'CONAN_', // Needed for Conan Package Manager.
  };

  return staticVariablesFilter.contains(environmentVariableName) ||
      variablePrefixesFilter.any(environmentVariableName.startsWith);
}

@internal
Map<String, String> filteredEnvironment(bool Function(String) include) => {
  for (final entry in Platform.environment.entries)
    if (include(entry.key.toUpperCase())) entry.key: entry.value,
};
