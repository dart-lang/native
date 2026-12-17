## 1.1.2-wip

- Bump `package:jni` dependency to 1.4.0.

## 1.1.1

- Remove deprecated `package` attribute from Android `AndroidManifest.xml` to
  fix AGP 9.3 warnings.

## 1.1.0

- Bump `package:jni` dependency to 1.2.1.

## 1.0.4+1

- Update Groovy Gradle property assignments to silence a warning.
- Documentation updates.

## 1.0.3

- Bump Kotlin version in examples.

## 1.0.2

- Use JNIgen 0.17.0.

## 1.0.1

- Add an example app.
- Fixed release mode crash by adding Proguard rules to preserve plugin Java
  classes.

## 1.0.0

- Initial version: Adds the `androidApplicationContext` and
  `androidActivity(int engineId)` APIs, which used to be part of package:jni.
