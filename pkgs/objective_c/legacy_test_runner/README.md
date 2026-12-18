Smoke test all the important Objective-C interop features, using the latest
version of `package:objective_c`, with bindings frozen at `ffigen 20.0.0` (the
oldest compatible version).

This package is intentionally excluded from the root pub workspace so it can
pin `ffigen: 20.0.0` in `pubspec.yaml`. Do not regenerate the frozen bindings
with a newer version of `ffigen` (`tool/ffigen.dart` is pinned to `20.0.0`, and
`../test/legacy_bindings_version_test.dart` guards against accidental updates).

```bash
dart pub get
dart test
```
