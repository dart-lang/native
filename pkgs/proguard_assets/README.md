# `package:proguard_assets`

Hook protocol extension for bundling ProGuard/R8 rule files (`.pro`) with
Android Dart and Flutter builds.

Build and link hooks can check `input.config.buildProguardAssets` and emit
`ProguardAsset`s pointing to generated `.pro` files. Embedders that do not
support ProGuard assets (such as `dart build cli` or non-Android Flutter
targets) omit this asset type from `buildAssetTypes`, so hooks remain a no-op.
