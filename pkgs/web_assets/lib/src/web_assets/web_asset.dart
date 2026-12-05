// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

/// @docImport 'dart:js_interop';
library;

import 'package:hooks/hooks.dart';

import 'syntax.g.dart';

/// An asset that can be loaded from a URI at runtime.
///
/// Unlike data assets, which only allow resolving their content, web assets
/// have a URI that can be passed to web APIs (like a `Worker` constructor).
///
/// A web asset is accessible in a Dart or Flutter application. To retrieve an
/// asset at runtime, the [id] is used. This enables access to the asset
/// irrespective of how and where the application is run.
///
/// A web uri asset must provide a [WebUriAsset.file]. The Dart and Flutter SDK
/// will bundle its contents with the final application.
final class WebUriAsset({
  /// The file to be bundled with the Dart or Flutter web application.
  ///
  /// The path must be an absolute path. Prefer constructing the path via
  /// [HookInput.outputDirectoryShared] or [HookInput.outputDirectory] for files
  /// emitted during a hook, and via [HookInput.packageRoot] for files which are
  /// part of the package.
  ///
  /// Note that a web URI asset resolves to the _content_ of the file as loaded
  /// at build time. Tools may assign an opaque URI to each file at build time.
  required final Uri file,

  /// The name of this asset, which must be unique for the package.
  ///
  /// Note that this does not necessarily influence the URI to the asset at
  /// runtime. Tools may assign opaque URIs to assets (and can, for example,
  /// replace names with a content hash). For a package emitting two web assets
  /// named `a.js` and `b.js`, a JavaScript `import './b.js'` statement is not
  /// guaranteed to work. Consider rewriting such files to receive URIs to load
  /// dynamically, or use tools like [import maps].
  ///
  /// [import maps]: https://developer.mozilla.org/en-US/docs/Web/HTML/Reference/Elements/script/type/importmap
  required final String name,

  /// The package which contains this asset.
  required final String package,

  final List<PreloadHint> preload = const [],

  /// For assets that can be loaded as modules (typically JavaScript files),
  /// this describes how to preload the asset.
  ///
  /// Unlike [preload], this instructs user agents to both fetch and parse the
  /// asset.
  ///
  /// [preload] and [modulePreload] can't both be enabled on the same asset.
  final ModulePreloadHint? modulePreload,
}) {
  /// The identifier for this web asset.
  ///
  /// A [WebUriAsset] has a string identifier called "asset id". Dart code that
  /// uses an asset references the asset using this asset id.
  ///
  /// An asset identifier consists of two elements, the `package` and `name`,
  /// which together make a library uri `package:<package>/<name>`. The package
  /// being part of the identifer prevents name collisions between assets of
  /// different packages.
  String get id => 'package:$package/$name';

  /// Constructs a [WebUriAsset] from an [EncodedAsset].
  factory WebUriAsset.fromEncoded(EncodedAsset asset) {
    assert(asset.isWebAsset);
    final syntaxNode = WebUriAssetEncodingSyntax.fromJson(
      asset.encoding,
      path: asset.encodingJsonPath ?? [],
    );
    final modulePreloadHint = syntaxNode.modulePreloadHint;
    return WebUriAsset(
      file: syntaxNode.file,
      name: syntaxNode.name,
      package: syntaxNode.package,
      preload: [
        for (final hint in syntaxNode.preloadHints ?? <PreloadHintSyntax>[])
          PreloadHint(
            type: PreloadHintType.values.byName(hint.as),
            mimeType: hint.mimeType,
            mediaQuery: hint.media,
            priority: FetchPriority._decode(hint.priority),
          ),
      ],
      modulePreload: modulePreloadHint == null
          ? null
          : ModulePreloadHint(
              type: ModulePreloadType.values.byName(modulePreloadHint.as),
              priority: FetchPriority._decode(modulePreloadHint.priority),
            ),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;

    return other is WebUriAsset &&
        other.package == package &&
        other.file.toFilePath() == file.toFilePath() &&
        other.name == name &&
        _listEquals(other.preload, preload) &&
        other.modulePreload == modulePreload;
  }

  @override
  int get hashCode => Object.hash(
    package,
    name,
    file.toFilePath(),
    Object.hashAll(preload),
    modulePreload,
  );

  EncodedAsset encode() {
    final encoding = WebUriAssetEncodingSyntax(
      file: file,
      name: name,
      package: package,
      preloadHints: preload.isEmpty
          ? null
          : [
              for (final hint in preload)
                PreloadHintSyntax(
                  as: hint.type.name,
                  media: hint.mediaQuery,
                  mimeType: hint.mimeType,
                  priority: hint.priority._encoded,
                ),
            ],
      modulePreloadHint: switch (modulePreload) {
        null => null,
        final hint => ModulePreloadHintSyntax(
          as: hint.type.name,
          priority: hint.priority._encoded,
        ),
      },
    );
    return EncodedAsset(WebUriAssetType.type, encoding.json);
  }

  @override
  String toString() => 'WebAsset(${encode().encoding})';
}

/// A hint instructing user agents to fetch a [WebUriAsset] before it's used.
///
/// Embedders may generate these hints as `<link rel="preload">` tags in a
/// generated `index.html` file.
final class PreloadHint({
  required final PreloadHintType type,
  final String? mimeType,

  /// When set, instruct user agents to only consider the hint when the media
  /// query matches.
  final String? mediaQuery,
  final FetchPriority priority = .auto,
}) {
  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;

    return other is PreloadHint &&
        other.type == type &&
        other.mimeType == mimeType &&
        other.mediaQuery == mediaQuery &&
        other.priority == priority;
  }

  @override
  int get hashCode => Object.hash(type, mimeType, mediaQuery, priority);

  @override
  String toString() =>
      'PreloadHint(type: ${type.name}, mimeType: $mimeType, '
      'mediaQuery: $mediaQuery, priority: ${priority.name})';
}

enum PreloadHintType {
  /// Preloads an asset intended to be loaded via `fetch()`.
  fetch,

  /// Preloads an asset intended to be used as a font.
  font,

  /// Preloads an asset intended to be embedded as an image.
  image,

  /// Preloads an asset intended to be added as a `<script>` element.
  ///
  /// JavaScript modules should be declared as a [ModulePreloadHint] instead.
  script,

  /// Preloads an asset intended to be used as a CSS stylesheet.
  style,

  /// Preloads an asset intended to be used as a WebVTT file.
  track,
}

/// A hint instructing user agents to fetch and decode a [WebUriAsset] before
/// it's imported.
///
/// Embedders may generate these hints as `<link rel="modulepreload">` tags in a
/// generated `index.html` file.
final class ModulePreloadHint({
  required final ModulePreloadType type,
  final FetchPriority priority = .auto,
}) {
  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;

    return other is ModulePreloadHint &&
        other.type == type &&
        other.priority == priority;
  }

  @override
  int get hashCode => Object.hash(type, priority);

  @override
  String toString() =>
      'ModulePreloadHint(type: ${type.name}, priority: ${priority.name})';
}

/// The type to prepare a [ModulePreloadHint] under.
enum ModulePreloadType {
  /// Preloads an asset intended to be referenced as a CSS module.
  style,

  /// Preloads an asset intended to be imported with `{type: 'json'}`.
  json,

  /// Preloads an asset intended to be imported with `{type: 'text'}`.
  text,

  /// Preloads an asset intended to be loaded with [addModule] in
  /// `AudioWorklet`.
  ///
  /// [addModule]: https://developer.mozilla.org/en-US/docs/Web/API/Worklet/addModule
  audioWorklet,

  /// Preloads an asset intended to be loaded with [addModule] in
  /// `CSS.paintWorklet`.
  ///
  /// [addModule]: https://developer.mozilla.org/en-US/docs/Web/API/CSS/paintWorklet_static
  paintWorklet,

  /// Prepares an asset intended to be loaded with [importModule] or with
  /// `<script type="module">`.
  script,

  /// Preloads an asset intended to be loaded as a service worker with
  /// `type: 'module'`.
  serviceWorker,

  /// Preloads an asset intended to be loaded as a shared worker with
  /// `type: 'module'`.
  sharedWorker,

  /// Preloads an asset intended to be loaded as a dedicated worker with
  /// `type: 'module'`.
  worker,
}

/// The priority with which a user agent should preload a web URI asset.
///
/// Defaults to [FetchPriority.auto].
///
/// See also: https://fetch.spec.whatwg.org/#request-priority
enum FetchPriority {
  high,
  low,
  auto;

  /// The value to write into the hook protocol, omitting the default.
  String? get _encoded => this == auto ? null : name;

  static FetchPriority _decode(String? value) =>
      value == null ? auto : values.byName(value);
}

bool _listEquals<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

extension WebUriAssetType on WebUriAsset {
  static const String type = WebAssetsWebUriAssetSyntax.typeValue;
}

/// Methods on [EncodedAsset] for [WebUriAsset]s.
extension EncodedWebUriAsset on EncodedAsset {
  bool get isWebAsset => type == WebUriAssetType.type;
  WebUriAsset get asWebUriAsset => .fromEncoded(this);
}
