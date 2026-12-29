## 0.3.0-wip

- **Breaking change**: Replaced `FfiGeneratorOptions.objectiveC` with
  `FfiGeneratorOptions.externalVersions`.
- **Breaking**: Replace `SwiftGenerator.include` with opt-in `visitors` and
  re-export `swift2objc`'s public AST and `Visitor` API.
- Automatically include `swift2objc`-generated wrappers in `ffigen` and make
  `SwiftGenerator.ffigen` optional (defaulting to
  `const FfiGeneratorOptions()`).
- Fix `SwiftGenerator` to only apply `output.module` to module-owned Swift
  interfaces and protocols, instead of stamping it onto imported Apple SDK
  classes and protocols.
- Fix `SwiftGenerator` to forward `target` (`target`, `sdk`, and
  `enableModules: true`) to `ffigen`'s `ObjectiveC` configuration so non-macOS
  targets (such as iOS frameworks like `UIKit`) work (#3932).
- Fix the generated Objective-C file importing a header from the temp directory.
  The header is now written next to the Objective-C file, or to the new
  `Output.objectiveCHeaderFile` (#3934).
- Delete the temp directory created by `SwiftGenerator.generate`.
- Bump `ffigen` dependency to `^24.0.0-wip`.

## 0.2.0

- Bump ffigen and swift2objc versions.

## 0.1.3

- Bump ffigen, objective_c, and swift2objc versions.
- Fix omitted delegation of `target` property from `SwiftGenerator` to `Swift2ObjCGenerator`.
- Support versions 3.x of `package:package_config`.

## 0.1.2

- Fix ffigen dependency version.

## 0.1.1

- Fix bug where `SwiftGenerator.ffigen.objectiveC.(interfaces|protocols).module`
  is ignored.

## 0.1.0

- MVP version.
