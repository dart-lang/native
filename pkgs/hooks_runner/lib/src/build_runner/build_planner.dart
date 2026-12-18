// Copyright (c) 2023, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:collection';
import 'dart:convert';
import 'dart:developer';

import 'package:file/file.dart';
import 'package:graphs/graphs.dart' as graphs;
import 'package:logging/logging.dart';
import 'package:meta/meta.dart';
import 'package:package_config/package_config.dart';

import '../package_layout/package_layout.dart';
import 'failure.dart';
import 'hook_io.dart';
import 'result.dart';

/// The order in which packages' build hooks should be run.
typedef BuildPlan = List<Package>;

@internal
class NativeAssetsBuildPlanner {
  final TimelineTask task;

  final PackageGraph packageGraph;
  final Uri dartExecutable;
  final Logger logger;
  final PackageLayout packageLayout;
  final FileSystem fileSystem;

  NativeAssetsBuildPlanner._({
    required this.task,
    required this.packageGraph,
    required this.dartExecutable,
    required this.logger,
    required this.packageLayout,
    required this.fileSystem,
  });

  static Future<NativeAssetsBuildPlanner> fromPackageConfigUri({
    required Uri packageConfigUri,
    required Uri dartExecutable,
    required Logger logger,
    required PackageLayout packageLayout,
    required FileSystem fileSystem,
    TimelineTask? task,
  }) async {
    final packageGraph = await PackageGraph.loadFromPackageConfigUri(
      fileSystem: fileSystem,
      packageConfigUri: packageConfigUri,
    );
    return NativeAssetsBuildPlanner._(
      packageGraph: packageGraph,
      dartExecutable: dartExecutable,
      logger: logger,
      packageLayout: packageLayout,
      fileSystem: fileSystem,
      task: task ?? TimelineTask(),
    );
  }

  final _hasHookCache = <(String, String), bool>{};

  /// Whether [packageName] contains a `hook/<hook>.dart` script.
  ///
  /// The filesystem check is cached per `(packageName, hook)`.
  Future<bool> hasHook(String packageName, Hook hook) async {
    final package = packageLayout.packageConfig[packageName];
    if (package == null || package.root.scheme != 'file') return false;
    final key = (packageName, hook.scriptName);
    return _hasHookCache[key] ??= await fileSystem
        .file(package.root.resolve('hook/').resolve(hook.scriptName))
        .exists();
  }

  /// All packages in the dependency subgraph of [runPackageName] with [hook],
  /// sorted by package name.
  ///
  /// When [includeDevDependencies] is `true`, direct dev dependencies of
  /// [runPackageName] (and their transitive regular dependencies) are included.
  ///
  /// Whether a package has native assets is defined by whether it contains
  /// a `hook/build.dart` or `hook/link.dart`. Individual package checks are
  /// cached across calls on this planner.
  Future<List<Package>> packagesWithHook(
    Hook hook, {
    required String runPackageName,
    required bool includeDevDependencies,
  }) => _packagesWithHookIn(
    hook,
    packageGraph.subGraph(
      runPackageName,
      includeDevDependencies: includeDevDependencies,
    ),
  );

  Future<List<Package>> _packagesWithHookIn(
    Hook hook,
    PackageGraph dependencyGraph,
  ) => _timeAsync(
    'BuildPlanner.packagesWithHook',
    arguments: {'hook': hook.toString()},
    () => findPackagesWithHookScript(
      packageLayout: packageLayout,
      packageGraph: dependencyGraph,
      fileSystem: fileSystem,
      logger: logger,
      scriptName: hook.scriptName,
      cache: _hasHookCache,
    ),
  );

  /// Plans in what order to run build hooks for [runPackageName].
  ///
  /// The hooks of packages not in the transitive dependencies of
  /// [runPackageName] (plus its direct dev dependencies when
  /// [includeDevDependencies] is `true`) will not be run.
  ///
  /// Returns a [Future] that completes with a [Result]. On success, the
  /// [Result] is a [Success] containing the [BuildPlan] (packages in the order
  /// their build hooks should execute) and the dependency subgraph. On failure,
  /// if a cyclic dependency is detected among packages with native asset build
  /// hooks, the [Result] is a [Failure] containing a
  /// [HooksRunnerFailure.projectConfig].
  Future<Result<(BuildPlan, PackageGraph), HooksRunnerFailure>>
  makeBuildHookPlan({
    required String runPackageName,
    required bool includeDevDependencies,
  }) async => _timeAsync(
    'BuildPlanner.makeBuildHookPlan',
    () async => _makeHookPlan(
      hookType: Hook.build,
      runPackageName: runPackageName,
      includeDevDependencies: includeDevDependencies,
      reverseOrder: false,
    ),
  );

  /// Plans in what order to run link hooks for [runPackageName].
  ///
  /// The hooks of packages not in the transitive dependencies of
  /// [runPackageName] (plus its direct dev dependencies when
  /// [includeDevDependencies] is `true`) will not be run.
  ///
  /// Returns a [Future] that completes with a [Result]. On success, the
  /// [Result] is a [Success] containing the [BuildPlan] (packages in the order
  /// their link hooks should execute) and the dependency subgraph. On failure,
  /// if a cyclic dependency is detected among packages with native asset link
  /// hooks, the [Result] is a [Failure] containing a
  /// [HooksRunnerFailure.projectConfig].
  Future<Result<(BuildPlan, PackageGraph), HooksRunnerFailure>>
  makeLinkHookPlan({
    required String runPackageName,
    required bool includeDevDependencies,
  }) async => _timeAsync(
    'BuildPlanner.makeLinkHookPlan',
    () async => _makeHookPlan(
      hookType: Hook.link,
      runPackageName: runPackageName,
      includeDevDependencies: includeDevDependencies,
      reverseOrder: true, // Key difference from [makeBuildHookPlan]
    ),
  );

  Future<Result<(BuildPlan, PackageGraph), HooksRunnerFailure>> _makeHookPlan({
    required Hook hookType,
    required String runPackageName,
    required bool includeDevDependencies,
    required bool reverseOrder,
  }) async {
    final dependencyGraph = packageGraph.subGraph(
      runPackageName,
      includeDevDependencies: includeDevDependencies,
    );
    final packagesWithNativeAssets = await _packagesWithHookIn(
      hookType,
      dependencyGraph,
    );
    if (packagesWithNativeAssets.length <= 1) {
      return Success((packagesWithNativeAssets, dependencyGraph));
    }

    final packageMap = {
      for (final package in packagesWithNativeAssets) package.name: package,
    };

    final components = dependencyGraph.computeStrongComponents(
      roots: [runPackageName],
    );
    final stronglyConnectedComponents = reverseOrder
        ? components.reversed
        : components;

    final result = <Package>[];
    for (final stronglyConnectedComponent in stronglyConnectedComponents) {
      final stronglyConnectedComponentWithNativeAssets = [
        for (final packageName in stronglyConnectedComponent)
          if (packageMap.containsKey(packageName)) packageName,
      ];

      if (stronglyConnectedComponentWithNativeAssets.length > 1) {
        stronglyConnectedComponentWithNativeAssets.sort();
        logger.severe(
          'Cyclic dependency for ${hookType.name} hooks in the '
          'following packages: $stronglyConnectedComponentWithNativeAssets.',
        );
        return const Failure(HooksRunnerFailure.projectConfig);
      } else if (stronglyConnectedComponentWithNativeAssets.length == 1) {
        result.add(
          packageMap[stronglyConnectedComponentWithNativeAssets.single]!,
        );
      }
    }

    return Success((result, dependencyGraph));
  }

  Future<T> _timeAsync<T>(
    String name,
    Future<T> Function() function, {
    Map<String, Object>? arguments,
  }) async {
    task.start(name, arguments: arguments);
    try {
      return await function();
    } finally {
      task.finish();
    }
  }
}

/// Retaining dependency information for a package reachable from workspace
/// roots.
typedef RetainingInfo = ({
  List<String> dependencyPath,
  bool isDevDependency,
  List<String> retainingRoots,
});

/// A graph of package dependencies.
///
/// This is encoded as a mapping from package name to list of package
/// dependencies.
class PackageGraph {
  final Map<String, List<String>> map;
  final Map<String, List<String>> devDependencies;
  final List<String> roots;
  late final Map<String, List<String>> _inverseMap = _computeInverseMap(map);

  PackageGraph(
    this.map, {
    this.devDependencies = const {},
    this.roots = const [],
  });

  /// Loads the full workspace `package_graph.json` next to [packageConfigUri].
  static Future<PackageGraph> loadFromPackageConfigUri({
    required FileSystem fileSystem,
    required Uri packageConfigUri,
  }) async {
    final packageGraphJsonFile = fileSystem.file(
      packageConfigUri.resolve('package_graph.json'),
    );
    assert(await packageGraphJsonFile.exists());
    final packageGraphJson = await packageGraphJsonFile.readAsString();
    return PackageGraph.fromPackageGraphJsonString(packageGraphJson);
  }

  /// Instead of a map of package -> dependencies, get the map of package ->
  /// dependents.
  static Map<String, List<String>> _computeInverseMap(
    Map<String, List<String>> graphMap,
  ) {
    final inverse = <String, List<String>>{};
    for (final packageName in graphMap.keys) {
      inverse.putIfAbsent(packageName, () => []);
      for (final dependency in graphMap[packageName]!) {
        inverse.putIfAbsent(dependency, () => []).add(packageName);
      }
    }
    return inverse;
  }

  factory PackageGraph.fromPackageGraphJsonString(String json) =>
      PackageGraph.fromPackageGraphJson(
        jsonDecode(json) as Map<dynamic, dynamic>,
      );

  factory PackageGraph.fromPackageGraphJson(Map<dynamic, dynamic> map) {
    final result = <String, List<String>>{};
    final devDependencies = <String, List<String>>{};
    final roots =
        (map['roots'] as List<dynamic>?)?.whereType<String>().toList() ?? [];
    final packages = map['packages'] as List<dynamic>;
    for (final package in packages) {
      final package_ = package as Map<dynamic, dynamic>;
      final name = package_['name'] as String;
      result[name] = (package_['dependencies'] as List<dynamic>)
          .whereType<String>()
          .toList();
      final devDeps = (package_['devDependencies'] as List<dynamic>?)
          ?.whereType<String>()
          .toList();
      if (devDeps != null && devDeps.isNotEmpty) {
        devDependencies[name] = devDeps;
      }
    }
    return PackageGraph(result, devDependencies: devDependencies, roots: roots);
  }

  Iterable<String> neighborsOf(String vertex) => map[vertex] ?? [];

  Iterable<String> inverseNeighborsOf(String vertex) =>
      _inverseMap[vertex] ?? [];

  Iterable<String> get vertices => map.keys;

  List<List<String>> computeStrongComponents({Iterable<String>? roots}) =>
      graphs.stronglyConnectedComponents(roots ?? vertices, neighborsOf);

  PackageGraph subGraph(
    String rootPackageName, {
    required bool includeDevDependencies,
  }) => subGraphFromRoots(
    [rootPackageName],
    includeDevDependencies: includeDevDependencies,
  );

  PackageGraph subGraphFromRoots(
    Iterable<String> rootPackageNames, {
    required bool includeDevDependencies,
  }) {
    final validRoots = rootPackageNames.where(map.containsKey).toSet().toList();
    if (validRoots.isEmpty) {
      // Some downstream tooling requested a package that doesn't exist.
      // This will likely lead to an error, so avoid building native assets.
      return PackageGraph({});
    }
    final rootNeighbors = includeDevDependencies
        ? {
            for (final root in validRoots)
              root: {...?map[root], ...?devDependencies[root]}.toList(),
          }
        : const <String, List<String>>{};
    List<String> neighbors(String vertex) =>
        rootNeighbors[vertex] ?? map[vertex] ?? const [];
    final visited = {...validRoots};
    final stack = [...validRoots];
    while (stack.isNotEmpty) {
      final current = stack.removeLast();
      for (final neighbor in neighbors(current)) {
        if (map.containsKey(neighbor) && visited.add(neighbor)) {
          stack.add(neighbor);
        }
      }
    }
    return PackageGraph({
      for (final vertex in visited)
        vertex: [
          for (final neighbor in neighbors(vertex))
            if (visited.contains(neighbor)) neighbor,
        ],
    }, roots: validRoots);
  }

  /// Computes retaining dependency information from [roots] to each reachable
  /// package, preferring regular `dependencies` over `dev_dependencies`.
  ///
  /// For each reachable package:
  /// * `dependencyPath` is a shortest dependency path starting from a root in
  ///   [roots] and ending with the package itself, preferring regular
  ///   `dependencies` over `dev_dependencies` (with alphabetical tie-breaking).
  /// * `isDevDependency` is `true` iff the package is reachable only via a
  ///   root's `dev_dependencies`.
  /// * `retainingRoots` is the sorted list of all roots in [roots] that can
  ///   reach the package (respecting [includeDevDependencies]).
  Map<String, RetainingInfo> retainingInfoFromRoots({
    required bool includeDevDependencies,
  }) {
    final validRoots = roots.where(map.containsKey).toSet().toList()..sort();
    if (validRoots.isEmpty) {
      return const {};
    }

    final shortestPaths =
        <String, ({List<String> path, bool isDevDependency})>{};

    void bfs(Queue<String> queue, {required bool isDevDependency}) {
      while (queue.isNotEmpty) {
        final current = queue.removeFirst();
        final currentPath = shortestPaths[current]!.path;
        final neighbors = map[current]!.toList()..sort();
        for (final neighbor in neighbors) {
          if (map.containsKey(neighbor) &&
              !shortestPaths.containsKey(neighbor)) {
            shortestPaths[neighbor] = (
              path: [...currentPath, neighbor],
              isDevDependency: isDevDependency,
            );
            queue.add(neighbor);
          }
        }
      }
    }

    // Pass 1: regular dependencies from all roots.
    final regularQueue = Queue<String>();
    for (final root in validRoots) {
      shortestPaths[root] = (path: [root], isDevDependency: false);
      regularQueue.add(root);
    }
    bfs(regularQueue, isDevDependency: false);

    // Pass 2: dev_dependencies of roots (only for packages not already reached
    // via regular dependencies).
    if (includeDevDependencies) {
      final devQueue = Queue<String>();
      for (final root in validRoots) {
        final devDeps = (devDependencies[root] ?? const []).toList()..sort();
        for (final devDep in devDeps) {
          if (map.containsKey(devDep) && !shortestPaths.containsKey(devDep)) {
            shortestPaths[devDep] = (
              path: [root, devDep],
              isDevDependency: true,
            );
            devQueue.add(devDep);
          }
        }
      }
      bfs(devQueue, isDevDependency: true);
    }

    // Compute which workspace roots can reach each package. Because validRoots
    // is already sorted, each list in retainingRoots is sorted and unique.
    final retainingRoots = <String, List<String>>{};
    for (final root in validRoots) {
      final visited = <String>{root};
      final stack = <String>[root];
      while (stack.isNotEmpty) {
        final current = stack.removeLast();
        (retainingRoots[current] ??= []).add(root);
        final neighbors = current == root && includeDevDependencies
            ? [...map[current]!, ...?devDependencies[current]]
            : map[current]!;
        for (final neighbor in neighbors) {
          if (map.containsKey(neighbor) && visited.add(neighbor)) {
            stack.add(neighbor);
          }
        }
      }
    }

    return {
      for (final entry in shortestPaths.entries)
        entry.key: (
          dependencyPath: entry.value.path,
          isDevDependency: entry.value.isDevDependency,
          retainingRoots: retainingRoots[entry.key]!,
        ),
    };
  }

  // coverage:ignore-start
  @override
  String toString() {
    final buffer = StringBuffer();
    buffer.writeln('PackageGraph(');
    for (final node in vertices) {
      buffer.writeln('  $node ->');
      for (final neighbor in neighborsOf(node)) {
        buffer.writeln('    $neighbor');
      }
    }
    buffer.writeln(')');
    return buffer.toString();
  }
  // coverage:ignore-end
}

/// The two types of scripts which are hooked into the compilation process.
///
/// The `build.dart` hook runs before, and the `link.dart` hook after
/// compilation. This enum holds static information about these hooks.
enum Hook {
  link('link'),
  build('build');

  final String _scriptName;

  const Hook(this._scriptName);

  String get scriptName => '$_scriptName.dart';
}
