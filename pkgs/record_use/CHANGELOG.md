## 1.1.2-wip

- Enforce `minItems` syntax validation on non-empty arrays in
  `Recordings.fromJson` (`definitions[].path`, `uses.static_calls[].uses`,
  `uses.instances[].uses`).
- Track header dependencies in the native code test project.
- Fix API documentation to note that factory constructors cannot be annotated
  with `@RecordUse()`.

## 1.1.1

- Fix quadratic deserialization performance and index corruption in
  `Recordings.fromJson`.

## 1.1.0

- Added `Recordings.+` to combine two recordings.

## 1.0.0

- Stable release.

## 0.6.0

- **Breaking Change**: Changed the JSON format and Dart API in various ways.

## 0.5.0

- Complete reimplementation of the package. The Dart API changed completely, the
  underlying JSON format changed completely, the internal architecture changed
  completely to be based on a JSON schema, the format can now express many more
  recordings, the code samples in the doc comments are now tested and up to
  date, and many more changes. This is by no means a final version, but will
  enable people to play with the current state of the implementation.

## 0.4.2

- Fix empty instance parsing.

## 0.4.1

- Fix bug in signature parsing.

## 0.4.0

- Update SDK constraint to `^3.5.0`.
- Rewrite API to expose less symbols.
- Remove locations for easier caching.

## 0.3.0

- Make `InstanceConstant` a `Constant`.
- Separate import from location uri.

## 0.2.0

- Use maps instead of lists in serialization.

## 0.1.1

- Fix repository link.

## 0.1.0

- Initial version.
