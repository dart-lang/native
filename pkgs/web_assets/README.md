[![package:web_assets](https://github.com/dart-lang/native/actions/workflows/native.yaml/badge.svg)](https://github.com/dart-lang/native/actions/workflows/native.yaml)
[![Coverage Status](https://coveralls.io/repos/github/dart-lang/native/badge.svg?branch=main)](https://coveralls.io/github/dart-lang/native?branch=main)
[![pub package](https://img.shields.io/pub/v/web_assets.svg)](https://pub.dev/packages/web_assets)
[![package publisher](https://img.shields.io/pub/publisher/web_assets.svg)](https://pub.dev/packages/data_assets/publisher)

A library to use in build (`hook/build.dart`) and link (`hook/link.dart`) hooks
for building and bundling assets for Dart web applications.

When a Dart application is built for the web, web assets are included as part
of the generated bundle and their URI can be resolved at runtime. These assets
are files contributed by packages and addressed by asset ID rather than a fixed
path.

Embedders may relocate or rename bundled asset files in the output bundle (for
example, adding content hashes such as `<stem>.<hash><ext>` for immutable HTTP
caching). File names, asset names, directory layouts, and relative paths
between separate `WebUriAsset`s are not guaranteed to be preserved. However,
embedders should preserve `WebUriAsset.file`'s extension so static hosts can
infer the HTTP `Content-Type` header required for strict MIME checks (such as
`.mjs` and `.wasm`), unless they serve the equivalent `Content-Type` explicitly:

- Always resolve each asset's runtime URI using its asset ID
  (`package:<package>/<name>`) instead of assuming a path or file name.
- Do not rely on relative imports or URLs between separate `WebUriAsset`s (such
  as `import './helper.mjs'` or `new URL('./module.wasm', import.meta.url)`).
  For multi-file outputs (such as JS modules with companion `.wasm` files),
  either bundle them into a single file in the hook, or emit each file as its
  own `WebUriAsset` and pass the resolved URIs into JavaScript to load via
  dynamic `import(uri)` or a callback like Emscripten's `locateFile`.

Web URI assets can be added in a build hook as follows:

<!-- file://./example/api/web_assets_snippet.dart -->
```dart
import 'package:hooks/hooks.dart';
import 'package:web_assets/web_assets.dart';

void main(List<String> args) async {
  await build(args, (input, output) async {
    if (input.config.buildWebUriAssets) {
      final packageName = input.packageName;
      final assetPathInPackage = input.packageRoot.resolve('...');
      final assetPathDownload = input.outputDirectoryShared.resolve('...');

      output.assets.webUri.add(
        WebUriAsset(
          package: packageName,
          name: '...',
          file: assetPathInPackage,
        ),
      );
    }
  });
}
```

For more documentation of hooks, refer to the API docs of
[`package:hooks`](https://pub.dev/packages/hooks).

## Status: Experimental

**NOTE**: This package is currently experimental and published under the
[labs.dart.dev](https://dart.dev/dart-team-packages) pub publisher in order to
solicit feedback. 

For packages in the labs.dart.dev publisher we generally plan to either graduate
the package into a supported publisher (dart.dev, tools.dart.dev) after a period
of feedback and iteration, or discontinue the package. These packages have a
much higher expected rate of API and breaking changes.

Your feedback is valuable and will help us evolve this package. 
For bugs, please file an issue in the 
[bug tracker](https://github.com/dart-lang/native/issues).

